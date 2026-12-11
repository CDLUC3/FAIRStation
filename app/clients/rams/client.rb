require "faraday"
require "json"
require "time"

module Rams
  # Read-only RAMS transport. Never follows redirects with the bearer token.
  class Client
    MIN_REQUEST_INTERVAL = 0.25
    MAX_RATE_LIMIT_RETRIES = 2
    MAX_RETRY_DELAY = 120

    def initialize(token:, base_url:, adapter: Faraday.default_adapter)
      raise Error, "RAMS token is missing" if token.blank?
      @connection = Faraday.new(url: base_url,
        headers: { "Authorization" => "Bearer #{token}", "Accept" => "application/json", "User-Agent" => "FAIRStation/1.0" },
        request: { open_timeout: 10, read_timeout: 60 }, ssl: { verify: true }) do |connection|
        connection.adapter(*adapter)
      end
    end

    def collection(resource, **filters)
      first = page(resource, number: 1, **filters)
      remaining = (2..first.total_pages).map do |number|
        page(resource, number: number, **filters).tap { |other| first.verify_consistency!(other, resource: resource) }
      end
      records = [ first, *remaining ].flat_map(&:records)
      verify_records!(records, total: first.total_count, resource: resource)
      { "data" => records, "total_count" => first.total_count }
    end

    def record(resource, id)
      get("#{resource}/#{Integer(id)}").fetch("data")
    end

    private

    def page(resource, number:, **filters)
      Page.parse(get(resource, **filters, page: number, per_page: 100), number: number, resource: resource)
    end

    def verify_records!(records, total:, resource:)
      ids = records.map { |row| row.fetch("id") }
      unless records.size == total && ids.uniq.size == ids.size
        raise Error, "RAMS count/duplicate mismatch for #{resource}"
      end
    rescue KeyError, TypeError, NoMethodError
      raise Error, "Invalid RAMS collection for #{resource}"
    end

    def get(path, **query)
      response = get_with_retries(path, query)
      verify_response!(response, path)
      JSON.parse(response.body)
    rescue JSON::ParserError
      raise Error, "Invalid RAMS JSON for #{path}"
    rescue Faraday::TimeoutError, Faraday::ConnectionFailed, Faraday::SSLError
      raise Error, "RAMS connection failed for #{path}; full run stopped"
    end

    def get_with_retries(path, query)
      response = paced_get(path, query)
      MAX_RATE_LIMIT_RETRIES.times do
        delay = rate_limit_wait(response)
        break unless delay

        sleep(delay)
        response = paced_get(path, query)
      end
      response
    end

    def rate_limit_wait(response)
      return unless response.status == 429
      delay = retry_delay(response["Retry-After"])
      return unless delay

      wait = [ delay, retry_delay(response["RateLimit-Reset"]) ].compact.max
      wait if wait <= MAX_RETRY_DELAY
    end

    def paced_get(path, query)
      if @next_request_at
        remaining = @next_request_at - monotonic_time
        sleep(remaining) if remaining.positive?
      end
      @next_request_at = monotonic_time + MIN_REQUEST_INTERVAL
      @connection.get(path, query)
    end

    def monotonic_time
      Process.clock_gettime(Process::CLOCK_MONOTONIC)
    end

    def retry_delay(header)
      value = header.to_s.strip
      return value.to_i if value.match?(/\A\d+\z/)

      [ (Time.httpdate(value) - Time.now).ceil, 0 ].max
    rescue ArgumentError
      nil
    end

    def verify_response!(response, path)
      return if response.success?
      raise NotFound, "RAMS HTTP 404 for #{path}" if response.status == 404
      raise Error, "RAMS HTTP #{response.status} for #{path}; full run stopped (Retry-After: #{response['Retry-After'] || 'none'})"
    end
  end
end
