module Matching
  class SearchByActivity < Dry::Operation
    def initialize(client: nil)
      @client = client
    end

    def call(station:, activity_id:)
      builder = ActivityWorksQueryBuilder.new(station:, activity_id:)
      search(builder.build, station, builder.activity)
    rescue ActiveRecord::RecordNotFound => error
      step Failure([ :activity_not_found, error.message ])
    rescue ActivityWorksQueryBuilder::InsufficientEvidence => error
      step Failure([ :insufficient_evidence, error.message ])
    rescue DmpWorks::Client::Error, Hit::InvalidWork => error
      step Failure([ :provider_error, error.message ])
    end

    private

    def search(document, station, activity)
      @client ||= DmpWorks::Client.new
      response = @client.search(document)
      context = { station:, research_activity: activity, pathway: "activity", retrieved_at: Time.current,
        source_system: "dmp_works", source_instance: @client.source_instance }
      response.fetch(:hits).map { |result| hit(result, context) }
    rescue Aws::Errors::InvalidSSOCredentials, Aws::Errors::InvalidSSOToken, Aws::Sigv4::Errors::MissingCredentialsError
      step Failure([ :provider_error, "AWS credentials unavailable. Check your AWS profile or role." ])
    end

    def hit(result, context)
      signals = result.slice(:matched_queries, :highlight, :authors, :institutions).compact_blank
      work = result.merge(kind: result[:work_type].to_s.strip.downcase)
      Hit.from_result(work, **context, signals:)
    end
  end
end
