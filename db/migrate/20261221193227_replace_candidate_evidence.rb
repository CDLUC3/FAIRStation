class ReplaceCandidateEvidence < ActiveRecord::Migration[8.1]
  def change
    raise ActiveRecord::MigrationError, "Expected an empty candidate_matches table." if select_value("SELECT 1 FROM candidate_matches LIMIT 1")

    create_evidence_table
    remove_check_constraint :candidate_matches,
      "evidence IS NOT NULL AND JSON_TYPE(evidence) IN ('OBJECT', 'ARRAY') AND JSON_LENGTH(evidence) > 0",
      name: "candidate_matches_evidence"
    remove_reference :candidate_matches, :research_activity, foreign_key: { on_delete: :nullify }
    remove_column :candidate_matches, :evidence, :json
  end

  private

  def create_evidence_table
    create_table :match_evidence do |t|
      t.references :candidate_match, null: false, index: false, foreign_key: { on_delete: :cascade }
      t.references :research_activity, foreign_key: { on_delete: :nullify }
      t.string :pathway, limit: 24, null: false
      add_source(t)
      t.timestamps
    end
  end

  def add_source(t)
    t.check_constraint "pathway IN ('station', 'activity', 'publication_list')", name: "match_evidence_pathway"
    t.string :source_system, limit: 128, null: false
    t.string :source_instance, limit: 128, null: false
    t.string :external_id, null: false
    t.datetime :retrieved_at, null: false
    t.json :signals, null: false
    t.check_constraint "JSON_TYPE(signals) IN ('OBJECT', 'ARRAY') AND JSON_LENGTH(signals) > 0", name: "match_evidence_signals"
    add_source_index(t)
  end

  def add_source_index(t)
    # Index non-project evidence as zero. MySQL allows multiple NULLs after projects are deleted.
    t.index "candidate_match_id, source_system, source_instance, external_id, pathway, (IF(pathway = 'activity', research_activity_id, 0))",
      unique: true, name: "index_match_evidence_on_source_and_context"
  end
end
