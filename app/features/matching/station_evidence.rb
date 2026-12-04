module Matching
  class StationEvidence
    Evidence = Data.define(:signal, :field, :term, :excerpt, :weight)

    def initialize(name:, context:, exclusions:, matcher: LiteralPhraseMatcher.new)
      @name = name
      @context = context
      @exclusions = exclusions
      @matcher = matcher
    end

    def for_work(**fields)
      station = find_evidence(fields, [ @name ], signal: :station_name, weight: 3)
      return [] unless station

      [ station,
        find_evidence(fields, @context, signal: :context, weight: 2),
        find_evidence(fields, @exclusions, signal: :exclusion, weight: -4) ].compact
    end

    private

    def find_evidence(fields, terms, signal:, weight:)
      fields.flat_map { |field, values| Array(values).map { |value| [ field, value.to_s.squish ] } }.each do |field, value|
        terms.each do |term|
          match = @matcher.match(value, term)
          return Evidence.new(signal:, field:, term:, excerpt: excerpt(value, match), weight:) if match
        end
      end
      nil
    end

    def excerpt(value, match)
      start = [ match.begin(0) - 55, 0 ].max
      finish = [ match.end(0) + 55, value.length ].min
      "#{'…' if start.positive?}#{value[start...finish]}#{'…' if finish < value.length}"
    end
  end
end
