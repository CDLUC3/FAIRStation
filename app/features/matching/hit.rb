module Matching
  # One normalized work returned by a station or activity search.
  Hit = Data.define(:station, :research_activity, :pathway, :source_system, :source_instance,
    :external_id, :retrieved_at, :work, :signals) do
    def source
      { source_system:, source_instance:, external_id: }
    end

    def evidence_key
      source.merge(pathway:, research_activity:)
    end
  end
end
