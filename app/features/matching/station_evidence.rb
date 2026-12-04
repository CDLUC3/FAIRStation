module Matching
  class StationEvidence
    Evidence = Data.define(:signal, :field, :term, :excerpt)

    def initialize(names:, context:, exclusions:, matcher: LiteralPhraseMatcher.new)
      @names = names.sort_by { |term| -term.length }
      @name_pattern = Regexp.union(@names.map { |name| matcher.pattern(name) })
      @context = context
      @exclusions = exclusions
      @matcher = matcher
    end

    def for_work(**metadata)
      fields = metadata.flat_map do |field, values|
        Array(values).map { |value| [ field, value.to_s.squish ] }
      end
      station = find_evidence(fields, @names, signal: :station_name)
      return [] unless station

      [ station,
        find_evidence(fields, @context, signal: :context, mask_names: true),
        find_evidence(fields, @exclusions, signal: :exclusion) ].compact
    end

    private

    def find_evidence(fields, terms, signal:, mask_names: false)
      fields.each do |field, value|
        searchable = mask_names ? value.gsub(@name_pattern) { |name| "\0" * name.length } : value
        terms.each do |term|
          match = @matcher.match(searchable, term)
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
