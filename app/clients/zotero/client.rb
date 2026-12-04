require "faraday"
require "json"

module Zotero
  class Client
    BASE_URL = "https://api.zotero.org"
    PAGE_SIZE = 100
    Snapshot = Data.define(:collections, :metadata)
    class Error < StandardError; end

    def initialize(api_key: nil, adapter: Faraday.default_adapter)
      @connection = Faraday.new(url: BASE_URL, headers: { "Accept" => "application/json", "Zotero-API-Version" => "3" },
        request: { open_timeout: 10, read_timeout: 60 }) do |connection|
        connection.headers["Zotero-API-Key"] = api_key if api_key.present?
        connection.adapter(*adapter)
      end
    end

    # Returns nil when Zotero confirms the supplied library version is current.
    def top_items(group_id:, since_version: nil)
      path = "/groups/#{Integer(group_id)}/items/top"
      first = fetch_page(path, 0, since_version: since_version)
      return if first.nil?

      snapshot(group_id, path, first)
    end

    private

    def snapshot(group_id, path, first)
      pages = []
      total, version = collect_pages(path, pages, first)
      keys = pages.flatten(1).map { |item| item["key"] if item.is_a?(Hash) }
      raise Error, "Missing or repeated Zotero key" if keys.any?(&:blank?) || keys.uniq.size != total

      Snapshot.new({ pages: pages }, { url: BASE_URL + path, group: group_id.to_s, total: total, version: version, retrieved_at: Time.current })
    end

    def collect_pages(path, pages, first)
      total = Integer(first.headers.fetch("Total-Results"), 10)
      version = first.headers.fetch("Last-Modified-Version")
      pages << checked_page(first, total, version, 0)
      PAGE_SIZE.step(total - 1, PAGE_SIZE) { |offset| pages << checked_page(fetch_page(path, offset), total, version, offset) }
      [ total, version ]
    rescue KeyError, ArgumentError
      raise Error, "Invalid Zotero pagination headers"
    end

    def fetch_page(path, offset, since_version: nil)
      response = @connection.get(path, limit: PAGE_SIZE, format: "json", include: "data", start: offset) do |request|
        request.headers["If-Modified-Since-Version"] = since_version.to_s unless since_version.nil?
      end
      return if !since_version.nil? && response.status == 304
      raise Error, "Zotero HTTP #{response.status} for #{path} at offset #{offset}" unless response.success?
      response
    rescue Faraday::Error => error
      raise Error, "Zotero request failed for #{path} at offset #{offset} (#{error.class})"
    end

    def checked_page(response, total, version, offset)
      page = JSON.parse(response.body)
      unless consistent_page?(response.headers, page, total, version, offset)
        raise Error, "Zotero page at offset #{offset} is incomplete or the library changed during retrieval"
      end
      page
    rescue JSON::ParserError
      raise Error, "Invalid Zotero JSON at offset #{offset}"
    end

    def consistent_page?(headers, page, total, version, offset)
      expected_size = [ PAGE_SIZE, total - offset ].min
      headers["Total-Results"] == total.to_s &&
        headers["Last-Modified-Version"] == version &&
        page.is_a?(Array) && page.size == expected_size
    end
  end
end
