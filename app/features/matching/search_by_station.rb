module Matching
  class SearchByStation < Dry::Operation
    def initialize(client: OpenAlex::Client.new)
      @client = client
    end

    def call(station:)
      name = station.name.to_s.tr('"', " ").squish
      step Failure([ :insufficient_evidence, "A station name is required." ]) if name.blank?

      works = step search(name)
      context = { station:, research_activity: nil, pathway: "station", retrieved_at: Time.current,
        source_system: "openalex", source_instance: @client.source_instance, signals: { matched_queries: [ "station_name" ], station_name: name } }
      works.map { |work| Hit.new(**context, external_id: work.fetch(:id), work: work.except(:id)) }
    end

    private

    def search(name)
      Success(@client.search_station_name(name))
    rescue OpenAlex::Client::Error => error
      Failure([ :provider_error, error.message ])
    end
  end
end
