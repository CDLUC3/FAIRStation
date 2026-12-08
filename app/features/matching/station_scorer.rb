module Matching
  class StationScorer
    def initialize(station_name: 3, context: 1, exclusion: -3)
      @weights = { station_name:, context:, exclusion: }.freeze
    end

    def score(signals)
      signals.uniq.sum { |signal| weight_for(signal) }
    end

    def weight_for(signal)
      @weights.fetch(signal)
    end
  end
end
