class CreateMatchReviews < ActiveRecord::Migration[8.1]
  def up
    add_column :candidate_matches, :scoring_version, :string
    create_table :match_reviews do |t|
      add_event(t)
      add_snapshot(t)
      add_constraints(t)
    end
    execute BACKFILL
  end

  def down
    raise ActiveRecord::IrreversibleMigration, "Review history would be lost" if select_value("SELECT 1 FROM match_reviews LIMIT 1")

    drop_table :match_reviews
    remove_column :candidate_matches, :scoring_version
  end

  private

  def add_event(t)
    t.references :candidate_match, null: false, foreign_key: true
    t.references :api_client, foreign_key: true
    t.references :original_review, foreign_key: { to_table: :match_reviews }
    t.string :event, null: false
    t.bigint :rams_user_id, null: false
    t.string :reviewer_name, null: false
    t.datetime :created_at, null: false
    add_decision_fields(t)
  end

  def add_decision_fields(t)
    t.bigint :rams_reserve_id
    t.bigint :rams_project_id
    t.string :dismiss_reason
    t.text :note
  end

  def add_snapshot(t)
    t.float :score
    t.string :scoring_version
    t.json :evidence
    t.json :suggested_projects
    t.json :excluded_kinds
    t.integer :queue_position
  end

  def add_constraints(t)
    t.check_constraint "rams_user_id > 0 AND (rams_reserve_id IS NULL OR rams_reserve_id > 0)", name: "match_reviews_rams_ids"
    t.check_constraint "queue_position IS NULL OR queue_position > 0", name: "match_reviews_position"
    t.check_constraint "rams_project_id IS NULL OR (event = 'confirmed' AND rams_project_id > 0)", name: "match_reviews_project"
    t.check_constraint EVENT_SHAPE, name: "match_reviews_event"
  end

  EVENT_SHAPE = <<~SQL.squish
    (event IN ('confirmed', 'dismissed') AND original_review_id IS NULL AND score IS NOT NULL
      AND evidence IS NOT NULL AND JSON_LENGTH(evidence) > 0)
    OR (event IN ('dismissal_updated', 'restored') AND original_review_id IS NOT NULL
      AND score IS NULL AND evidence IS NULL AND scoring_version IS NULL AND suggested_projects IS NULL
      AND excluded_kinds IS NULL AND queue_position IS NULL)
  SQL

  # Only attributed RAMS decisions have a known reviewer. Earlier versions
  # did not record the caller, ranking context or previous edits.
  BACKFILL = <<~SQL
    INSERT INTO match_reviews
      (candidate_match_id, event, rams_user_id, reviewer_name, created_at, rams_project_id,
       dismiss_reason, note, score, evidence)
    SELECT id, IF(review_status = 'rejected', 'dismissed', 'confirmed'),
           decided_by_rams_user_id, decided_by_name, reviewed_at, rams_project_id,
           dismiss_reason, review_note, reviewed_score, reviewed_evidence
      FROM candidate_matches
     WHERE decided_by_rams_user_id IS NOT NULL AND review_status IN ('confirmed', 'rejected')
  SQL
end
