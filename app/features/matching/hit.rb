module Matching
  # One normalized work returned by a station or activity search.
  class Hit < Data.define(:station, :research_activity, :pathway, :source_system, :source_instance,
    :external_id, :retrieved_at, :work, :signals)
    class InvalidWork < StandardError; end

    def self.from_result(result, **context)
      id = result.fetch(:id)
      unless id.is_a?(String) && id.present? && id.length <= 255 && result.values_at(:title, :doi).compact.all?(String)
        raise InvalidWork, "Invalid work identity or title from #{context.fetch(:source_system)}."
      end

      new(**context, external_id: id, work: work_attributes(result))
    end

    def source
      { source_system:, source_instance:, external_id: }
    end

    def evidence_key
      source.merge(pathway:, research_activity:)
    end

    def self.work_attributes(result)
      doi = Imports::DoiExtractor.extract(result[:doi])
      raise InvalidWork, "Work DOI exceeds the storage limit." if doi && doi.length > 255

      kind = result[:kind]
      date = result[:publication_date]
      published_on = full_date(date.to_s)
      year = result.fetch(:publication_year, date).to_s[/\A[1-9]\d{3}\z/]&.to_i
      { **result.slice(:url), title: result[:title], doi:, kind: Output::KINDS.include?(kind) ? kind : "other",
        published_on:, published_year: published_on&.year || year }
    end

    def self.full_date(date)
      Date.iso8601(date) if date.match?(/\A[1-9]\d{3}-\d{2}-\d{2}\z/)
    rescue Date::Error
      nil
    end
    private_class_method :work_attributes, :full_date
  end
end
