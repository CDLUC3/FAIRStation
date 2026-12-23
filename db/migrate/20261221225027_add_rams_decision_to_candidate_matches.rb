class AddRamsDecisionToCandidateMatches < ActiveRecord::Migration[8.1]
  def change
    change_table :candidate_matches, bulk: true do |t|
      t.bigint :decided_by_rams_user_id
      t.string :decided_by_name
      # RAMS can select a project that has not been imported here.
      t.bigint :rams_project_id
      t.string :dismiss_reason
      t.index [ :station_id, :review_status, :reviewed_at ], name: "index_candidate_matches_on_station_review"
    end

    add_check_constraint :candidate_matches, RAMS_DECISION, name: "candidate_matches_rams_decision"
  end

  # Existing snapshots and automatic library confirmations have no RAMS reviewer.
  RAMS_DECISION = <<~SQL.squish
    (decided_by_rams_user_id IS NULL AND decided_by_name IS NULL AND rams_project_id IS NULL AND dismiss_reason IS NULL)
    OR (decided_by_rams_user_id IS NOT NULL AND decided_by_rams_user_id > 0 AND decided_by_name IS NOT NULL
      AND CHAR_LENGTH(TRIM(decided_by_name)) > 0 AND reviewed_at IS NOT NULL AND (
        (review_status = 'confirmed' AND dismiss_reason IS NULL AND review_note IS NULL
          AND (rams_project_id IS NULL OR rams_project_id > 0))
        OR (review_status = 'rejected' AND rams_project_id IS NULL
          AND (dismiss_reason IS NULL OR dismiss_reason IN ('not_this_reserve', 'duplicate', 'not_research_output', 'other')))
      ))
  SQL
end
