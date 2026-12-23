class AddDeferralToCandidateMatches < ActiveRecord::Migration[8.1]
  def change
    change_table :candidate_matches, bulk: true do |t|
      t.datetime :deferred_at
      t.bigint :deferred_by_rams_user_id
      t.string :deferred_by_name
      t.text :deferral_note
      t.index [ :station_id, :deferred_at ], name: "index_candidate_matches_on_station_deferral"
    end
    add_check_constraint :candidate_matches, DEFERRAL, name: "candidate_matches_deferral"
  end

  DEFERRAL = <<~SQL.squish
    (deferred_at IS NULL AND deferred_by_rams_user_id IS NULL AND deferred_by_name IS NULL AND deferral_note IS NULL)
    OR (deferred_at IS NOT NULL AND review_status = 'pending' AND deferred_by_rams_user_id IS NOT NULL
      AND deferred_by_rams_user_id > 0 AND deferred_by_name IS NOT NULL AND CHAR_LENGTH(TRIM(deferred_by_name)) > 0)
  SQL
end
