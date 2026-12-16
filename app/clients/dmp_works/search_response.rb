module DmpWorks
  class SearchResponse
    def initialize(payload, track_total: true)
      @payload = payload
      @track_total = track_total
    end

    def to_h
      validate_search!
      page = @payload.fetch(:hits)
      total, relation = match_count(page) if @track_total || page.key?(:total)
      hits = page.fetch(:hits).map { |hit| extract_hit(hit) }
      { total:, total_relation: relation, took_ms: @payload.fetch(:took), hits: }
    end

    private

    def validate_search!
      unless @payload in { timed_out: false, took: Integer => took, hits: { hits: Array },
                           _shards: { failed: 0, total: Integer => total, successful: Integer => successful } }
        raise Client::Error, "Incomplete or invalid OpenSearch response. Check timeout and shard status."
      end
      if took.negative? || total.negative? || total != successful || @payload[:terminated_early] || @payload.key?(:error)
        raise Client::Error, "OpenSearch did not complete the search."
      end
    end

    def match_count(page)
      unless page in { total: { value: Integer => count, relation: "eq" | "gte" => relation } }
        raise Client::Error, "Invalid OpenSearch match count."
      end
      raise Client::Error, "Invalid OpenSearch match count." if count.negative? || (relation == "eq" && count < page[:hits].size)
      [ count, relation ]
    end

    def extract_hit(hit)
      unless hit in { _id: String => id, _score: Numeric | nil => score, _source: Hash => source }
        raise Client::Error, "Invalid OpenSearch hit."
      end
      work = source.slice(:doi, :title, :publication_date, :work_type)
      work[:authors] = extract_entries(source, :authors, :full, :orcid) if source.key?(:authors)
      work[:institutions] = extract_entries(source, :institutions, :name, :ror) if source.key?(:institutions)
      { id:, score:, **work, **evidence(hit) }
    end

    def extract_entries(source, key, *fields)
      entries = source.fetch(key)
      return if entries.nil?
      raise Client::Error, "Invalid OpenSearch #{key}." unless entries.is_a?(Array) && entries.all?(Hash)

      entries.map { |entry| entry.slice(*fields) }
    end

    def evidence(hit)
      matched_queries = hit.fetch(:matched_queries, [])
      highlight = hit.fetch(:highlight, {})
      unless matched_queries.is_a?(Array) && matched_queries.all?(String) &&
             highlight.is_a?(Hash) && highlight.values.all? { |fragments| fragments.is_a?(Array) && fragments.all?(String) }
        raise Client::Error, "Invalid OpenSearch match evidence."
      end
      { matched_queries:, highlight: }
    end
  end
end
