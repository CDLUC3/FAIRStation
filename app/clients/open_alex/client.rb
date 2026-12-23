require "faraday"

module OpenAlex
  class Client
    HOST = "api.openalex.org"
    BASIC_PAGING_LIMIT = 10_000
    PAGE_SIZE = 100
    RETURN_FIELDS = "id,doi,display_name,publication_year,publication_date,type,authorships,primary_location"
    class Error < StandardError; end

    def initialize(api_key: Rails.application.credentials.dig(:openalex, :api_key), adapter: Faraday.default_adapter)
      headers = { "Accept" => "application/json" }
      headers["Authorization"] = "Bearer #{api_key}" if api_key.present?
      @first_page = api_key.present? ? { cursor: "*" } : { page: 1 }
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
      page = @first_page
      seen = Set.new
      works = []
      while page
        raise Error, "Repeated OpenAlex cursor" unless seen.add?(page)
        page = append_page(works, name, page)
      end
      works
    end

    private

    def fetch_page(name, page)
      # Relevance ties can reorder works between cursor requests.
      response = @connection.get("/works", search: %("#{name}"), **page, sort: "publication_date:desc", per_page: PAGE_SIZE, select: RETURN_FIELDS)
      raise Error, "OpenAlex works search returned HTTP #{response.status}" unless response.success?

      JSON.parse(response.body)
    rescue JSON::ParserError
      raise Error, "OpenAlex returned invalid JSON"
    rescue Faraday::Error
      raise Error, "OpenAlex works search could not connect or timed out"
    end

    def append_page(works, name, page)
      payload = fetch_page(name, page)
      meta = payload["meta"] if payload.is_a?(Hash)
      raise Error, "Invalid OpenAlex search metadata" unless meta.is_a?(Hash) && !meta["timed_out"]
      validate_results(payload["results"], meta["count"], works.size)
      payload["results"].each { |work| works << extract_work(work) }
      next_page(page, meta) if works.size < meta["count"]
    end

    def validate_results(results, count, retrieved)
      return if count.is_a?(Integer) && results.is_a?(Array) && results.size == [ count - retrieved, PAGE_SIZE ].min

      raise Error, "Incomplete OpenAlex search results"
    end

    def next_page(params, meta)
      if params[:page]
        raise Error, "Configure openalex.api_key for searches over 10,000 results" if meta["count"] > BASIC_PAGING_LIMIT
        return { page: params[:page] + 1 }
      end

      cursor = meta["next_cursor"]
      raise Error, "Missing OpenAlex cursor" unless cursor.is_a?(String) && cursor.present?
      { cursor: }
    end

    def extract_work(work)
      id = work["id"].to_s[%r{\Ahttps://openalex\.org/(W\d+)\z}, 1] if work.is_a?(Hash)
      raise Error, "Invalid OpenAlex work" unless id

      { id:, doi: work["doi"], title: work["display_name"], url: work["id"], kind: work["type"].to_s.tr("-", "_"),
        publication_date: work["publication_date"], publication_year: work["publication_year"],
        authors: authors(work), venue: work.dig("primary_location", "source", "display_name") }
    rescue TypeError
      raise Error, "Invalid OpenAlex citation"
    end

    def authors(work)
      Array(work["authorships"]).filter_map do |entry|
        author = entry["author"] if entry.is_a?(Hash)
        next unless author.is_a?(Hash) && author["display_name"].present?

        { full: author["display_name"], orcid: author["orcid"] }
      end
    end
  end
end
