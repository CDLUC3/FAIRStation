require "test_helper"

class DmpWorks::ClientTest < ActiveSupport::TestCase
  ENDPOINT = "https://vpc-example.us-west-2.es.amazonaws.com"
  COMPLETE = { timed_out: false, _shards: { total: 2, successful: 2, failed: 0 }, hits: { hits: [] } }

  # Exercise Net::HTTP configuration and the real signer, capturing only the wire request.
  class Transport < Net::HTTP
    attr_accessor :reply
    attr_reader :sent

    def request(request)
      @sent = request
      reply
    end
  end

  def client(payload, status: Net::HTTPOK, tunnel_port: nil, **options)
    response = status.new("1.1", status == Net::HTTPOK ? "200" : "403", "")
    response.define_singleton_method(:body) { payload.to_json }
    factory = ->(*args) { @connection = Transport.new(*args) }
    client = build_client(factory, tunnel_port, **options)
    @connection.reply = response
    client
  end

  def build_client(factory, tunnel_port, **options)
    DmpWorks::Client.new(endpoint: ENDPOINT, region: "us-west-2", **options,
                         credentials: Aws::Credentials.new("example", "secret", "token"),
                         transport: factory, tunnel_port:)
  end

  test "returns named matches and highlights with the work" do
    hit = { _source: { doi: "10.1234/test", title: "Fen", publication_date: "2020-01-01" },
            matched_queries: [ "pi_name_with_context", "project_keyword_0" ], highlight: { title: [ "<em>Fen</em>" ] } }
    hits = client(COMPLETE.merge(hits: { hits: [ hit ] })).search({})
    assert_equal hit[:_source].merge(hit.except(:_source)), hits.sole
  end

  test "uses the loopback tunnel and verifies TLS for the remote domain" do
    client(COMPLETE, tunnel_port: "9443").search({})
    assert_equal "127.0.0.1", @connection.ipaddr
    assert_equal 9443, @connection.port
    assert_equal URI(ENDPOINT).host, @connection.address
    assert_predicate @connection, :use_ssl?
    assert_equal OpenSSL::SSL::VERIFY_PEER, @connection.verify_mode
    assert @connection.verify_hostname
  end

  test "signs the exact search body for the remote domain over a loopback tunnel" do
    document = { query: { match_all: {} } }
    client(COMPLETE, tunnel_port: "9443", index: "works-v1").search(document)
    request = @connection.sent
    assert_equal "/works-v1/_search", request.path
    assert_equal "POST", request.method
    assert_equal JSON.generate(document), request.body
    assert_equal URI(ENDPOINT).host, request["host"]
    assert_equal "token", request["x-amz-security-token"]
    assert_match %r{/us-west-2/es/aws4_request}, request["authorization"]
    assert_equal Digest::SHA256.hexdigest(request.body), request["x-amz-content-sha256"]
  end

  test "completed empty response on direct HTTPS" do
    previous_index = ENV.delete("DMP_WORKS_INDEX")
    assert_empty client(COMPLETE).search({})
    assert_equal "/works-index/_search", @connection.sent.path
    assert_nil @connection.ipaddr
    assert_equal 443, @connection.port
  ensure
    ENV["DMP_WORKS_INDEX"] = previous_index
  end

  test "failed and partial responses cannot produce an empty preview" do
    [ COMPLETE.merge(timed_out: true), COMPLETE.merge(terminated_early: true),
      COMPLETE.merge(_shards: { total: 2, successful: 1, failed: 1 }), {}, nil ].each do |payload|
      assert_raises(DmpWorks::Client::Error) { client(payload).search({}) }
    end
    error = assert_raises(DmpWorks::Client::Error) { client({}, status: Net::HTTPForbidden).search({}) }
    assert_match(/403/, error.message)
  end
end
