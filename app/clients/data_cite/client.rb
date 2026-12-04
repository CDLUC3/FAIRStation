require "faraday"

module DataCite
  class Client
    Page = Data.define(:works, :total)
    PAGE_SIZE = 100
    class Error < StandardError; end

    def initialize(adapter: Faraday.default_adapter)
      @connection = Faraday.new(url: "https://api.datacite.org", request: { open_timeout: 10, timeout: 25 }) do |http|
        http.adapter(*adapter)
      end
    end

    def search_station_name(name)
      response = @connection.get("/dois", { query: %Q("#{name.gsub(%r{\\}) { |slash| slash * 2 }}"), "page[size]" => PAGE_SIZE })
      raise Error, "DataCite returned HTTP #{response.status}" unless response.success?
      parse(response.body)
    rescue JSON::ParserError, KeyError, TypeError, NoMethodError
      raise Error, "Invalid DataCite result"
    rescue Faraday::Error
      raise Error, "DataCite search failed"
    end

    private

    def parse(body)
      payload = JSON.parse(body)
      rows = payload.fetch("data")
      total = payload.fetch("meta").fetch("total")
      unless rows.is_a?(Array) && total.is_a?(Integer) && total >= 0 && rows.size == [ total, PAGE_SIZE ].min
        raise Error, "Incomplete DataCite result page"
      end
      Page.new(works: rows.map { |row| normalize(row) }, total:)
    end

    def normalize(row)
      fields = row.fetch("attributes")
      doi = row.fetch("id").downcase
      unless doi.match?(%r{\A10\.\d{4,9}/\S+\z}) && fields.fetch("doi").downcase == doi && fields.fetch("state") == "findable"
        raise Error, "Invalid Findable DOI record"
      end
      title = fields.fetch("titles").first&.fetch("title")
      descriptions = fields.fetch("descriptions").map { |item| item.fetch("description") }
      { id: doi, doi:, title:, year: fields["publicationYear"], fields: { title:, description: descriptions } }
    end
  end
end
