class RemoveActivityAndEvidenceFromCandidateMatches < ActiveRecord::Migration[8.1]
  def change
    remove_check_constraint :candidate_matches,
      "evidence IS NOT NULL AND JSON_TYPE(evidence) IN ('OBJECT', 'ARRAY') AND JSON_LENGTH(evidence) > 0",
      name: "candidate_matches_evidence"
    remove_column :candidate_matches, :evidence, :json
    remove_reference :candidate_matches, :research_activity, foreign_key: { on_delete: :nullify }
  end
end
