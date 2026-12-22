class CreateMatchConflicts < ActiveRecord::Migration[8.1]
  def change
    create_table :match_conflicts do |t|
      t.references :station, null: false, foreign_key: true
      t.references :research_activity, foreign_key: { on_delete: :nullify }
      add_source(t)
      add_claim(t)
      t.timestamps
    end
  end

  private

  def add_source(t)
    t.string :pathway, limit: 24, null: false
    t.check_constraint "pathway IN ('station', 'activity')", name: "match_conflicts_pathway"
    t.string :source_system, limit: 128, null: false
    t.string :source_instance, limit: 128, null: false
    t.string :external_id, null: false
    t.index "station_id, source_system, source_instance, external_id, (IF(pathway = 'station', 0, research_activity_id))",
      unique: true, name: "index_match_conflicts_on_source_and_context"
  end

  def add_claim(t)
    t.string :reason, null: false
    t.check_constraint "reason IN ('identity_conflict', 'title_conflict')", name: "match_conflicts_reason"
    t.json :work, null: false
    t.json :existing_output, null: false
    t.json :signals, null: false
    t.datetime :retrieved_at, null: false
    t.datetime :resolved_at
  end
end
