require "faraday"

module OpenAlex
  class Client
    HOST = "api.openalex.org"
    PAGE_SIZE = 100
    FIELDS = "id,doi,display_name,publication_year,publication_date,type"
    class Error < StandardError; end

    def initialize(api_key: Rails.application.credentials.dig(:openalex, :api_key), adapter: Faraday.default_adapter)
      headers = { "Accept" => "application/json" }
      headers["Authorization"] = "Bearer #{api_key}" if api_key.present?
      @connection = Faraday.new(url: "https://#{HOST}", headers:, request: { open_timeout: 10, read_timeout: 25 }) do |connection|
        connection.adapter(*adapter)
      end
    end

    def source_instance
      HOST
    end

    def search_station_name(name)
      response = @connection.get("/works", search: %("#{name}"), per_page: PAGE_SIZE, select: FIELDS)
      raise Error, "OpenAlex works search returned HTTP #{response.status}" unless response.success?

      results(JSON.parse(response.body)).map { |work| normalize(work) }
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

    def normalize(work)
      id = work["id"].to_s[%r{\Ahttps://openalex\.org/(W\d+)\z}, 1] if work.is_a?(Hash)
      raise Error, "Invalid OpenAlex work" unless id && id.size <= 255 && work.values_at("doi", "display_name").compact.all?(String)

      doi = Imports::DoiExtractor.extract(work["doi"])
      raise Error, "OpenAlex DOI exceeds the storage limit" if doi && doi.length > 255
      { id:, doi:, title: work["display_name"], url: work["id"], kind: kind(work["type"]), **publication(work) }
    end

    def kind(type)
      value = type.to_s.tr("-", "_")
      Output::KINDS.include?(value) ? value : "other"
    end

    def publication(work)
      date = work["publication_date"].to_s
      year = work["publication_year"].to_s[/\A[1-9]\d{3}\z/]&.to_i
      published_on = Date.iso8601(date) if date.match?(/\A[1-9]\d{3}-\d{2}-\d{2}\z/)
      { published_on:, published_year: published_on&.year || year }
    rescue Date::Error
      { published_on: nil, published_year: year }
    end
  end
end
