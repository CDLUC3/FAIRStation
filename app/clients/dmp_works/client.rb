require "aws-sdk-core"
require "faraday"

module DmpWorks
  class Client
    class Error < StandardError; end

    def initialize(endpoint: ENV["DMP_WORKS_ENDPOINT"], region: ENV["AWS_REGION"],
                   index: ENV.fetch("DMP_WORKS_INDEX", "works-index"),
                   credentials: nil, adapter: Faraday.default_adapter)
      raise Error, "Invalid DMP_WORKS_INDEX." unless index.match?(/\A[a-z0-9][a-z0-9._-]*\z/)
      @url = search_url(endpoint, index)
      @connection = Faraday.new(url: @url, request: { open_timeout: 5, read_timeout: 30 }) do |connection|
        connection.adapter(*adapter)
      end
      @signer = with_credential_errors { signer(region, credentials) }
    end

    def search(document)
      body = JSON.generate(document)
      response = @connection.post(@url.request_uri, body, signed_headers(body))
      raise Error, "OpenSearch returned HTTP #{response.status}." unless response.success?

      preview(response.body, document)
    rescue Faraday::Error => error
      raise Error, "OpenSearch connection failed (#{error.class})."
    end

    private

    def search_url(endpoint, index)
      origin = URI.parse(endpoint.to_s)
      unless origin.is_a?(URI::HTTPS) && origin.host.present? && (1..65535).cover?(origin.port) &&
             [ "", "/" ].include?(origin.path) && !origin.userinfo && !origin.query && !origin.fragment
        raise Error, "Set DMP_WORKS_ENDPOINT to the HTTPS origin of the OpenSearch domain."
      end
      origin + "/#{index}/_search"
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
      signature = with_credential_errors do
        @signer.sign_request(http_method: "POST", url: @url, body:, headers:)
      end
      headers.merge(signature.headers)
    end

    def with_credential_errors
      yield
    rescue Aws::Errors::InvalidSSOCredentials, Aws::Errors::InvalidSSOToken, Aws::SSO::Errors::UnauthorizedException
      raise Error, "AWS SSO session expired or invalid. Run aws sso login for your AWS profile and retry."
    rescue Aws::Errors::MissingCredentialsError, Aws::Sigv4::Errors::MissingCredentialsError, Aws::Errors::NoSuchProfileError,
           Aws::Errors::NoSourceCredentialsError, Aws::Errors::ServiceError, Seahorse::Client::NetworkingError
      raise Error, "AWS credentials unavailable. Check your AWS profile or role."
    end

    def preview(body, document)
      track_total = document.fetch(:track_total_hits) { document["track_total_hits"] }
      Preview.build(JSON.parse(body.to_s, symbolize_names: true), track_total: track_total != false)
    rescue JSON::ParserError
      raise Error, "Invalid JSON in OpenSearch response."
    end
  end
end
