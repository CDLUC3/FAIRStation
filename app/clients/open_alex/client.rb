require "faraday"

module OpenAlex
  class Client
    HOST = "api.openalex.org"
    PAGE_SIZE = 100
    RETURN_FIELDS = "id,doi,display_name,publication_year,publication_date,type"
    class Error < StandardError; end

    def initialize(api_key: Rails.application.credentials.dig(:openalex, :api_key), adapter: Faraday.default_adapter)
      headers = { "Accept" => "application/json" }
      headers["Authorization"] = "Bearer #{api_key}" if api_key.present?
      @connection = Faraday.new(url: "https://#{HOST}", headers:, request: { open_timeout: 10, read_timeout: 25 }) do |connection|
        connection.adapter(*adapter)
      end
    end

    def self.station_phrase(name)
      name.tr('"', " ").squish if name
    end

    def source_instance
      HOST
    end

    def search_station_name(name)
      response = @connection.get("/works", search: %("#{name}"), per_page: PAGE_SIZE, select: RETURN_FIELDS)
      raise Error, "OpenAlex works search returned HTTP #{response.status}" unless response.success?

      results(JSON.parse(response.body)).map { |work| extract_work(work) }
    rescue JSON::ParserError
      raise Error, "OpenAlex returned invalid JSON"
    rescue Faraday::Error
      raise Error, "OpenAlex works search could not connect or timed out"
    end

    private

    def results(payload)
      meta = payload["meta"] if payload.is_a?(Hash)
      raise Error, "Invalid OpenAlex search metadata" unless meta.is_a?(Hash) && !meta["timed_out"]
      count = meta["count"]
      works = payload["results"]
      return works if count.is_a?(Integer) && count >= 0 && works.is_a?(Array) && works.size == [ count, PAGE_SIZE ].min

      raise Error, "Incomplete OpenAlex search results"
    end

    def extract_work(work)
      id = work["id"].to_s[%r{\Ahttps://openalex\.org/(W\d+)\z}, 1] if work.is_a?(Hash)
      raise Error, "Invalid OpenAlex work" unless id

      { id:, doi: work["doi"], title: work["display_name"], url: work["id"], kind: work["type"].to_s.tr("-", "_"),
        publication_date: work["publication_date"], publication_year: work["publication_year"] }
    end
  end
end
