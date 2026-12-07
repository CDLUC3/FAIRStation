module Matching
  class StationEvidence
    Evidence = Data.define(:signal, :field, :term, :excerpt)

    def initialize(name:, context:, exclusions:, matcher: LiteralPhraseMatcher.new)
      @name = name
      @context = context
      @exclusions = exclusions
      @matcher = matcher
    end

    def for_work(title:, abstract:)
      fields = { title: title.to_s.squish, abstract: abstract.to_s.squish }
      station = find_evidence(fields, [ @name ], signal: :station_name)
      return [] unless station

      [ station,
        find_evidence(fields, @context, signal: :context),
        find_evidence(fields, @exclusions, signal: :exclusion) ].compact
    end

    private

    def find_evidence(fields, terms, signal:)
      fields.each do |field, value|
        terms.each do |term|
          match = @matcher.match(value, term)
          return Evidence.new(signal:, field:, term:, excerpt: excerpt(value, match)) if match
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
