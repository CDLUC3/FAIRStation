class CreateMatchEvidence < ActiveRecord::Migration[8.1]
  def change
    create_table :match_evidence do |t|
      t.references :candidate_match, null: false, index: false, foreign_key: { on_delete: :cascade }
      t.references :research_activity, foreign_key: { on_delete: :nullify }
      add_provenance(t)
      add_identity_index(t)
      t.timestamps
    end
  end

  private

  def add_provenance(t)
    t.string :pathway, limit: 16, null: false
    t.string :source_system, limit: 128, null: false
    t.string :source_instance, limit: 128, null: false
    t.string :external_id, null: false
    t.datetime :retrieved_at, null: false
    t.json :signals, null: false
    t.check_constraint "pathway IN ('station', 'activity')", name: "match_evidence_pathway"
    t.check_constraint "JSON_TYPE(signals) IN ('OBJECT', 'ARRAY') AND JSON_LENGTH(signals) > 0", name: "match_evidence_signals"
  end

  def add_identity_index(t)
    # Station searches need a non-NULL key for MySQL uniqueness. Deleted activities
    # keep their own evidence, even when several links to the same work become NULL.
    t.index "candidate_match_id, source_system, source_instance, external_id, (IF(pathway = 'station', 0, research_activity_id))",
      unique: true, name: "index_match_evidence_on_source_and_context"
  end
end
