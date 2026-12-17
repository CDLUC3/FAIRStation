module Matching
  class SearchByActivity < Dry::Operation
    def initialize(client: nil)
      @client = client
    end

    def call(station:, activity_id:)
      activity, document = step build_query(station, activity_id)
      step search(document, station, activity)
    end

    private

    def build_query(station, activity_id)
      builder = ActivityWorksQueryBuilder.new(station:, activity_id:)
      Success([ builder.activity, builder.build ])
    rescue ActiveRecord::RecordNotFound => error
      Failure([ :activity_not_found, error.message ])
    rescue ActivityWorksQueryBuilder::InsufficientEvidence => error
      Failure([ :insufficient_evidence, error.message ])
    end

    def search(document, station, activity)
      client = @client || DmpWorks::Client.new
      response = client.search(document)
      context = { station:, research_activity: activity, pathway: "activity", retrieved_at: Time.current,
        source_system: "dmp_works", source_instance: client.source_instance }
      Success(response.fetch(:hits).map { |result| hit(result, context) })
    rescue DmpWorks::Client::Error => error
      Failure([ :provider_error, error.message ])
    end

    def hit(result, context)
      id = result.fetch(:id)
      unless id.present? && id.length <= 255 && result.values_at(:title, :doi).compact.all?(String)
        raise DmpWorks::Client::Error, "Invalid work identity or title in OpenSearch response."
      end

      signals = result.slice(:matched_queries, :highlight, :authors, :institutions).compact_blank
      Hit.new(**context, external_id: id, work: work(result), signals:)
    end

    def work(result)
      kind = result[:work_type].to_s.strip.downcase
      date = result[:publication_date].to_s
      published_on = full_date(date)
      doi = Imports::DoiExtractor.extract(result[:doi])
      raise DmpWorks::Client::Error, "OpenSearch DOI exceeds the storage limit." if doi && doi.length > 255
      { title: result[:title], doi:,
        kind: Output::KINDS.include?(kind) ? kind : "other", published_on:,
        published_year: published_on&.year || date[/\A[1-9]\d{3}\z/]&.to_i }
    end

    def full_date(date)
      Date.iso8601(date) if date.match?(/\A[1-9]\d{3}-\d{2}-\d{2}\z/)
    rescue Date::Error
      nil
    end
  end
end
