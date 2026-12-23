module Matching
  class SearchByStation < Dry::Operation
    def initialize(client: OpenAlex::Client.new)
      @client = client
    end

    def call(station:)
      names = [ station.name, station.short_name ].map { |name| OpenAlex::Client.station_phrase(name) }.compact_blank.uniq(&:downcase)
      step Failure([ :insufficient_evidence, "A station name is required." ]) if names.empty?

      hits = names.flat_map { |name| search(station, name) }
      hits.group_by(&:external_id).values.map { |matches| merge_names(matches) }
    end

    private

    def merge_names(matches)
      hit = matches.first
      names = matches.map { |match| match.signals.fetch(:station_name) }.uniq
      return hit if names.one?

      hit.with(signals: hit.signals.merge(station_names: names))
    end

    def search(station, name)
      works = @client.search_station_name(name)
      context = { station:, research_activity: nil, pathway: "station", retrieved_at: Time.current,
        source_system: "openalex", source_instance: @client.source_instance }
      works.map { |work| station_hit(work, name, context) }
    rescue OpenAlex::Client::Error, Hit::InvalidWork => error
      step Failure([ :provider_error, error.message ])
    end

    private

    def station_hit(work, name, context)
      signals = work.slice(:authors, :venue).compact_blank.merge(matched_queries: [ "station_name" ], station_name: name)
      Hit.from_result(work, **context, signals:)
    end
  end
end
