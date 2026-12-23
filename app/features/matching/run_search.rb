module Matching
  # A failed search writes nothing. A failed save affects only that hit.
  class RunSearch < Dry::Operation
    def call(search:, **context)
      hits = step search.call(**context)
      failures = save_hits_and_collect_failures(hits)
      summary = { hits: hits.size, saved: hits.size - failures.size, failures: }
      step Failure([ :partial_save, summary ]) if failures.any?
      summary
    end

    private

    def save_hits_and_collect_failures(hits)
      save = SaveMatch.new
      hits.filter_map do |hit|
        result = save.call(hit)
        { id: hit.external_id, doi: hit.work[:doi], reason: result.failure }.compact if result.failure?
      end
    end
  end
end
