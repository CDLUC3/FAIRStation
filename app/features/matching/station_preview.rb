module Matching
  class StationPreview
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
      evidence = @evidence.for_work(**work.fetch(:fields) { work.slice(:title, :abstract) })
      return if evidence.empty?

      Lead.new(id: work.fetch(:id), doi: work[:doi], title: work[:title].presence || "Untitled",
        year: work[:year], evidence:)
    end

    def clean_terms(terms)
      terms.map(&:squish).reject(&:empty?)
    end
  end
end
