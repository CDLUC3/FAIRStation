module Matching
  class StationPreview
    Candidate = Data.define(:id, :doi, :title, :year, :evidence) do
      def score = evidence.sum(&:weight)

      def strong_lead?
        signals = evidence.map(&:signal)
        signals.include?(:station_name) && signals.include?(:context) && !signals.include?(:exclusion)
      end
    end
    Result = Data.define(:candidates, :examined, :total)

    def initialize(client:, name:, context: [], exclusions: [])
      @client = client
      @name = name.squish
      raise ArgumentError, "Use a station name without double quotes" if @name.empty? || @name.include?('"')

      @evidence = StationEvidence.new(name: @name, context: clean_terms(context), exclusions: clean_terms(exclusions))
    end

    def call
      page = @client.search_station_name(@name)
      candidates = page.works.filter_map { |work| candidate_for(work) }
      candidates.sort_by! { |candidate| [ -candidate.score, candidate.title.downcase, candidate.id ] }
      Result.new(candidates:, examined: page.works.size, total: page.total)
    end

    private

    def candidate_for(work)
      evidence = @evidence.for_work(title: work[:title], abstract: work[:abstract])
      return if evidence.empty?

      Candidate.new(id: work.fetch(:id), doi: work[:doi], title: work[:title].presence || "Untitled",
        year: work[:year], evidence:)
    end

    def clean_terms(terms)
      terms.map(&:squish).reject(&:empty?)
    end
  end
end
