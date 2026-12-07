require "faraday"
require "json"

module OpenAlex
  class Client
    BASE_URL = "https://api.openalex.org"
    PAGE_SIZE = 100
    WORK_FIELDS = %w[id doi display_name publication_year abstract_inverted_index].join(",")
    SearchPage = Data.define(:works, :total)
    class Error < StandardError; end

    def initialize(api_key: nil, adapter: Faraday.default_adapter)
      @api_key = api_key.presence
      @connection = Faraday.new(url: BASE_URL, headers: { "Accept" => "application/json" },
        request: { open_timeout: 10, read_timeout: 25 }) do |connection|
        connection.adapter(*adapter)
      end
    end

    def search_station_name(name)
      response = @connection.get("/works", search_params(name))
      raise Error, "OpenAlex works search returned HTTP #{response.status}" unless response.success?

      parse_search_page(response.body)
    rescue JSON::ParserError
      raise Error, "OpenAlex works search returned invalid JSON"
    rescue Faraday::Error
      raise Error, "OpenAlex works search could not connect or timed out"
    end

    private

    def search_params(name)
      params = { "search.title_and_abstract" => %Q("#{name}"), "per_page" => PAGE_SIZE, "select" => WORK_FIELDS }
      params["api_key"] = @api_key if @api_key
      params
    end

    def parse_search_page(body)
      payload = JSON.parse(body)
      metadata = payload["meta"] if payload.is_a?(Hash)
      raise Error, "OpenAlex works search returned an invalid result" unless metadata.is_a?(Hash)
      raise Error, "OpenAlex works search timed out with partial results" if metadata["timed_out"] == true

      works = payload["results"]
      total = metadata["count"]
      raise Error, "OpenAlex works search returned an incomplete first page" unless complete_page?(works, total)
      SearchPage.new(works: works.map { |work| normalize_work(work) }, total:)
    end

    def complete_page?(works, total)
      return false unless total.is_a?(Integer) && total >= 0
      return false unless works.is_a?(Array)
      return false unless works.size == [ total, PAGE_SIZE ].min

      works.all? { |work| work.is_a?(Hash) && work["id"].present? }
    end

    def normalize_work(work)
      { id: work.fetch("id"), doi: work["doi"], title: work["display_name"], year: work["publication_year"],
        abstract: abstract_text(work["abstract_inverted_index"]) }
    end

    def abstract_text(index)
      words = []
      index&.each { |word, positions| positions.each { |position| words[position] = word } }
      words.join(" ")
    end
  end
end
