require "aws-sdk-core"
require "faraday"

module DmpWorks
  class Client
    class Error < StandardError; end

    attr_reader :source_instance

    def initialize(endpoint: ENV["DMP_WORKS_ENDPOINT"], region: ENV["AWS_REGION"],
                   index: ENV.fetch("DMP_WORKS_INDEX", "works-index"),
                   credentials: nil, adapter: Faraday.default_adapter)
      raise Error, "Invalid DMP_WORKS_INDEX." unless index.match?(/\A[a-z0-9][a-z0-9._-]*\z/)
      @source_instance = index_url(endpoint, index).to_s
      @url = URI("#{@source_instance}/_search")
      @connection = Faraday.new(url: @url, request: { open_timeout: 5, read_timeout: 30 }) do |connection|
        connection.adapter(*adapter)
      end
      @signer = signer(region, credentials)
    end

    def search(document)
      body = JSON.generate(document)
      response = @connection.post(@url.request_uri, body, signed_headers(body))
      raise Error, "OpenSearch returned HTTP #{response.status}." unless response.success?

      parse_response(response.body, document)
    rescue Faraday::Error => error
      raise Error, "OpenSearch connection failed (#{error.class})."
    end

    private

    def index_url(endpoint, index)
      origin = URI.parse(endpoint.to_s)
      unless origin.is_a?(URI::HTTPS) && origin.host.present? && (1..65535).cover?(origin.port) &&
             [ "", "/" ].include?(origin.path) && !origin.userinfo && !origin.query && !origin.fragment
        raise Error, "Set DMP_WORKS_ENDPOINT to the HTTPS origin of the OpenSearch domain."
      end
      origin + "/#{index}"
    rescue URI::InvalidURIError
      raise Error, "Invalid DMP_WORKS_ENDPOINT."
    end

    def signer(region, credentials)
      raise Error, "Set AWS_REGION to the OpenSearch domain region." if region.blank?
      # Use the SDK's configured provider without calling an STS operation.
      credentials ||= Aws::STS::Client.new(region:).config.credentials
      raise Error, "AWS credentials unavailable. Check your AWS profile or role." unless credentials
      Aws::Sigv4::Signer.new(service: "es", region:, credentials_provider: credentials)
    end

    def signed_headers(body)
      headers = { "content-type" => "application/json" }
      signature = @signer.sign_request(http_method: "POST", url: @url, body:, headers:)
      headers.merge(signature.headers)
    end

    def parse_response(body, document)
      track_total = document.fetch(:track_total_hits) { document["track_total_hits"] }
      payload = JSON.parse(body.to_s, symbolize_names: true)
      SearchResponse.new(payload, track_total: track_total != false).to_h
    rescue JSON::ParserError
      raise Error, "Invalid JSON in OpenSearch response."
    end
  end
end
