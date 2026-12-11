require "aws-sdk-core"
require "net/http"

module DmpWorks
  class Client
    class Error < StandardError; end

    def initialize(endpoint: ENV["DMP_WORKS_ENDPOINT"], region: ENV["AWS_REGION"],
                   index: ENV.fetch("DMP_WORKS_INDEX", "works-index"), tunnel_port: ENV["DMP_WORKS_TUNNEL_PORT"],
                   credentials: nil, transport: Net::HTTP.method(:new))
      raise Error, "Invalid DMP_WORKS_INDEX." unless index.match?(/\A[a-z0-9][a-z0-9._-]*\z/)
      @url = search_url(endpoint, index)
      @http = connection(transport, tunnel_port)
      @signer = signer(region, credentials)
    end

    def search(document)
      response = @http.request(signed_request(document))
      raise Error, "OpenSearch returned HTTP #{response.code}." unless response.is_a?(Net::HTTPSuccess)

      hits_from(JSON.parse(response.body, symbolize_names: true))
    rescue JSON::ParserError
      raise Error, "Invalid JSON in OpenSearch response."
    rescue IOError, SystemCallError, SocketError, Timeout::Error, OpenSSL::SSL::SSLError, Net::HTTPBadResponse => error
      raise Error, "OpenSearch connection failed (#{error.class})."
    end

    private

    def search_url(endpoint, index)
      origin = URI.parse(endpoint.to_s)
      unless origin.is_a?(URI::HTTPS) && origin.host.present? && [ "", "/" ].include?(origin.path) &&
             !origin.userinfo && !origin.query && !origin.fragment
        raise Error, "Set DMP_WORKS_ENDPOINT to the HTTPS origin of the OpenSearch domain."
      end
      origin + "/#{index}/_search"
    rescue URI::InvalidURIError
      raise Error, "Invalid DMP_WORKS_ENDPOINT."
    end

    def connection(transport, tunnel_port)
      port = tunnel_port ? Integer(tunnel_port, 10, exception: false) : @url.port
      raise Error, "Invalid connection port." unless (1..65535).cover?(port)
      http = transport.call(@url.host, port, nil)
      http.ipaddr = "127.0.0.1" if tunnel_port
      configure_https(http)
    end

    def configure_https(http)
      http.use_ssl = true
      http.verify_mode = OpenSSL::SSL::VERIFY_PEER
      http.verify_hostname = true
      http.open_timeout = 5
      http.read_timeout = 30
      http
    end

    def signer(region, credentials)
      raise Error, "Set AWS_REGION to the OpenSearch domain region." if region.blank?
      credentials ||= Aws::CredentialProviderChain.new.resolve
      raise Error, "AWS credentials unavailable. Check your AWS profile or role." unless credentials
      Aws::Sigv4::Signer.new(service: "es", region:, credentials_provider: credentials)
    end

    def signed_request(document)
      request = Net::HTTP::Post.new(@url.request_uri, "Content-Type" => "application/json")
      request.body = JSON.generate(document)
      signature = @signer.sign_request(http_method: "POST", url: @url, body: request.body,
                                       headers: { "content-type" => request.content_type })
      signature.headers.each { |name, value| request[name] = value }
      request
    end

    def hits_from(payload)
      unless payload in { timed_out: false, _shards: { failed: 0, total: Integer => total, successful: Integer => successful },
                          hits: { hits: Array => hits } }
        raise Error, "Incomplete or invalid OpenSearch response. Check timeout and shard status."
      end
      if total != successful || payload[:terminated_early] || payload.key?(:error)
        raise Error, "OpenSearch did not complete the search."
      end

      hits.map { |hit| preview_hit(hit) }
    end

    def preview_hit(hit)
      raise Error, "OpenSearch hit missing _source." unless hit in { _source: Hash => source }
      source.slice(:doi, :title, :publication_date).merge(
        matched_queries: hit.fetch(:matched_queries, []), highlight: hit.fetch(:highlight, {})
      )
    end
  end
end
