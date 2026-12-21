module Matching
  class SearchByStation < Dry::Operation
    def initialize(client: OpenAlex::Client.new)
      @client = client
    end

    def call(station:)
      name = OpenAlex::Client.station_phrase(station.name)
      step Failure([ :insufficient_evidence, "A station name is required." ]) if name.blank?

      works = @client.search_station_name(name)
      context = { station:, research_activity: nil, pathway: "station", retrieved_at: Time.current,
        source_system: "openalex", source_instance: @client.source_instance, signals: { matched_queries: [ "station_name" ], station_name: name } }
      works.map { |work| Hit.from_result(work, **context) }
    rescue OpenAlex::Client::Error, Hit::InvalidWork => error
      step Failure([ :provider_error, error.message ])
    end
  end
end
