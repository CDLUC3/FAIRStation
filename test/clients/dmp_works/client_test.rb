require "test_helper"

class DmpWorks::ClientTest < ActiveSupport::TestCase
  ENDPOINT = "https://vpc-example.us-west-2.es.amazonaws.com"
  COMPLETE = { took: 12, timed_out: false, _shards: { total: 2, successful: 2, failed: 0 },
               hits: { total: { value: 0, relation: "eq" }, hits: [] } }
  EMPTY_RESPONSE = { total: 0, total_relation: "eq", took_ms: 12, hits: [] }

  setup do
    @stubs = Faraday::Adapter::Test::Stubs.new
  end

  def client(**options)
    DmpWorks::Client.new(endpoint: ENDPOINT, region: "us-west-2", index: "works-index", **options,
                         credentials: Aws::Credentials.new("example", "secret", "token"),
                         adapter: [ :test, @stubs ])
  end

  def stub_search(payload, status: 200)
    @stubs.post("/works-index/_search") { [ status, {}, payload.to_json ] }
  end

  test "defaults to works-index and accepts a completed empty response" do
    previous_index = ENV.delete("DMP_WORKS_INDEX")
    stub_search(COMPLETE)
    default_client = DmpWorks::Client.new(endpoint: ENDPOINT, region: "us-west-2", adapter: [ :test, @stubs ],
                                          credentials: Aws::Credentials.new("example", "secret"))
    assert_equal EMPTY_RESPONSE, default_client.search({})
    @stubs.verify_stubbed_calls
  ensure
    ENV["DMP_WORKS_INDEX"] = previous_index
  end

  test "missing and malformed response bodies raise client errors" do
    [ nil, "{bad" ].each do |body|
      @stubs.post("/works-index/_search") { [ 200, {}, body ] }
      assert_raises(DmpWorks::Client::Error) { client.search({}) }
    end
  end

  test "passes the requested total tracking option through to the search response" do
    stub_search(COMPLETE.merge(hits: { hits: [] }))
    assert_equal EMPTY_RESPONSE.merge(total: nil, total_relation: nil), client.search("track_total_hits" => false)
  end

  test "signs the exact JSON sent to the selected index with temporary credentials" do
    document = { query: { match_all: {} } }
    @stubs.post("/works-v1/_search") do |env|
      assert_equal ENDPOINT, env.url.origin
      assert_equal JSON.generate(document), env.body
      assert_signed_request(env)
      [ 200, {}, COMPLETE.to_json ]
    end
    assert_equal EMPTY_RESPONSE, client(index: "works-v1").search(document)
    @stubs.verify_stubbed_calls
  end

  test "the source identifies the selected index regardless of the endpoint's trailing slash" do
    [ ENDPOINT, "#{ENDPOINT}/" ].each do |endpoint|
      assert_equal "#{ENDPOINT}/works-v1", client(endpoint:, index: "works-v1").source_instance
    end
  end

  test "rejects invalid domains and index names before searching" do
    [ "http://example.org", "#{ENDPOINT}:65536", "#{ENDPOINT}/path", "#{ENDPOINT}?q=test" ].each do |endpoint|
      assert_raises(DmpWorks::Client::Error) { client(endpoint:) }
    end
    assert_raises(DmpWorks::Client::Error) { client(index: "works/other") }
  end

  test "a connection failure cannot produce an empty result" do
    @stubs.post("/works-index/_search") { raise Faraday::TimeoutError }
    assert_raises(DmpWorks::Client::Error) { client.search({}) }
  end

  test "failed and partial responses cannot produce an empty result" do
    [ COMPLETE.merge(timed_out: true), COMPLETE.merge(terminated_early: true),
      COMPLETE.merge(_shards: { total: 2, successful: 1, failed: 1 }), {}, nil ].each do |payload|
      stub_search(payload)
      assert_raises(DmpWorks::Client::Error) { client.search({}) }
    end
    stub_search({}, status: 403)
    error = assert_raises(DmpWorks::Client::Error) { client.search({}) }
    assert_match(/403/, error.message)
  end

  private

  def assert_signed_request(env)
    headers = env.request_headers
    assert_equal "application/json", headers["Content-Type"]
    assert_equal URI(ENDPOINT).host, headers["Host"]
    assert_equal "token", headers["x-amz-security-token"]
    assert_match %r{/us-west-2/es/aws4_request}, headers["Authorization"]
    assert_equal Digest::SHA256.hexdigest(env.body), headers["x-amz-content-sha256"]
  end
end
