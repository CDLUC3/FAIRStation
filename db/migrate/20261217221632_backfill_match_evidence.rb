class BackfillMatchEvidence < ActiveRecord::Migration[8.1]
  class Candidate < ActiveRecord::Base
    self.table_name = "candidate_matches"
  end

  class MatchEvidence < ActiveRecord::Base
    self.table_name = "match_evidence"
  end

  def up
    Candidate.where("research_activity_id IS NOT NULL OR evidence->>'$.source_system' = 'openalex'").find_in_batches do |batch|
      rows = batch.flat_map { |candidate| evidence_for(candidate) }
      MatchEvidence.insert_all(rows) if rows.any?
    end
  end

  def down
    # Leave match evidence intact when rolling back application code. The original
    # activity column and review snapshots are unchanged, and up is repeatable.
  end

  private

  def evidence_for(candidate)
    common = { candidate_match_id: candidate.id, signals: signals_for(candidate.evidence) }
    rows = []
    rows << common.merge(activity_link(candidate)) if candidate.research_activity_id
    source = openalex_source(candidate.evidence)
    rows << common.merge(source) if source
    rows
  end

  def signals_for(evidence)
    signals = evidence["signals"] if evidence.is_a?(Hash)
    return signals if (signals.is_a?(Array) || signals.is_a?(Hash)) && signals.present?

    evidence
  end

  # The old link has no provider metadata. Record when we read the local assertion.
  def activity_link(candidate)
    { pathway: "activity", research_activity_id: candidate.research_activity_id, source_system: "fair_station",
      source_instance: "candidate_matches", external_id: candidate.id.to_s, retrieved_at: Time.current }
  end

  def openalex_source(evidence)
    return unless evidence.is_a?(Hash) && evidence["source_system"] == "openalex"
    return unless evidence.values_at("source_instance", "source_id", "retrieved_at").all?(&:present?)

    { pathway: "station", research_activity_id: nil, source_system: "openalex", source_instance: evidence["source_instance"],
      external_id: evidence["source_id"], retrieved_at: Time.iso8601(evidence["retrieved_at"]) }
  end
end
