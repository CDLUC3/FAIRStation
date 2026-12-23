# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[8.1].define(version: 2026_12_23_184657) do
  create_table "activity_people", charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.bigint "research_activity_id", null: false
    t.bigint "person_id", null: false
    t.string "role"
    t.boolean "active", default: true, null: false
    t.boolean "is_principal_investigator", default: false, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "affiliation_source_id"
    t.string "affiliation_name"
    t.string "affiliation_ror_id"
    t.index "`research_activity_id`, `person_id`, (coalesce(concat(_utf8mb4'role:',`role`),_utf8mb4'missing'))", name: "index_activity_people_on_activity_person_and_role", unique: true
    t.index ["person_id"], name: "index_activity_people_on_person_id"
    t.index ["research_activity_id"], name: "index_activity_people_on_research_activity_id"
  end

  create_table "activity_stations", charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.bigint "research_activity_id", null: false
    t.bigint "station_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["research_activity_id", "station_id"], name: "index_activity_stations_on_research_activity_id_and_station_id", unique: true
    t.index ["research_activity_id"], name: "index_activity_stations_on_research_activity_id"
    t.index ["station_id"], name: "index_activity_stations_on_station_id"
  end

  create_table "api_clients", charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.string "name", null: false
    t.string "source_instance", limit: 128, null: false
    t.string "token_digest", limit: 64, null: false
    t.boolean "active", default: true, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["token_digest"], name: "index_api_clients_on_token_digest", unique: true
  end

  create_table "candidate_matches", charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.bigint "station_id", null: false
    t.bigint "output_id", null: false
    t.float "score", null: false
    t.string "review_status", default: "pending", null: false
    t.text "review_note"
    t.float "reviewed_score"
    t.json "reviewed_evidence"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.datetime "reviewed_at"
    t.bigint "decided_by_rams_user_id"
    t.string "decided_by_name"
    t.bigint "rams_project_id"
    t.string "dismiss_reason"
    t.datetime "deferred_at"
    t.bigint "deferred_by_rams_user_id"
    t.string "deferred_by_name"
    t.text "deferral_note"
    t.string "scoring_version"
    t.index ["output_id"], name: "index_candidate_matches_on_output_id"
    t.index ["station_id", "deferred_at"], name: "index_candidate_matches_on_station_deferral"
    t.index ["station_id", "output_id"], name: "index_candidate_matches_on_station_id_and_output_id", unique: true
    t.index ["station_id", "review_status", "reviewed_at"], name: "index_candidate_matches_on_station_review"
    t.check_constraint "((`decided_by_rams_user_id` is null) and (`decided_by_name` is null) and (`rams_project_id` is null) and (`dismiss_reason` is null)) or ((`decided_by_rams_user_id` is not null) and (`decided_by_rams_user_id` > 0) and (`decided_by_name` is not null) and (char_length(trim(`decided_by_name`)) > 0) and (`reviewed_at` is not null) and (((`review_status` = _utf8mb4'confirmed') and (`dismiss_reason` is null) and (`review_note` is null) and ((`rams_project_id` is null) or (`rams_project_id` > 0))) or ((`review_status` = _utf8mb4'rejected') and (`rams_project_id` is null) and ((`dismiss_reason` is null) or (`dismiss_reason` in (_utf8mb4'not_this_reserve',_utf8mb4'duplicate',_utf8mb4'not_research_output',_utf8mb4'other'))))))", name: "candidate_matches_rams_decision"
    t.check_constraint "((`deferred_at` is null) and (`deferred_by_rams_user_id` is null) and (`deferred_by_name` is null) and (`deferral_note` is null)) or ((`deferred_at` is not null) and (`review_status` = _utf8mb4'pending') and (`deferred_by_rams_user_id` is not null) and (`deferred_by_rams_user_id` > 0) and (`deferred_by_name` is not null) and (char_length(trim(`deferred_by_name`)) > 0))", name: "candidate_matches_deferral"
    t.check_constraint "((`review_status` = _utf8mb4'pending') and (`reviewed_score` is null) and (`reviewed_evidence` is null)) or ((`review_status` in (_utf8mb4'confirmed',_utf8mb4'rejected')) and (`reviewed_score` is not null) and (`reviewed_evidence` is not null) and (json_type(`reviewed_evidence`) in (_utf8mb4'OBJECT',_utf8mb4'ARRAY')) and (json_length(`reviewed_evidence`) > 0))", name: "candidate_matches_review_snapshot"
    t.check_constraint "`review_status` in (_utf8mb4'pending',_utf8mb4'confirmed',_utf8mb4'rejected')", name: "candidate_matches_review_status"
  end

  create_table "import_runs", charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.string "source_system", limit: 128, null: false
    t.string "source_instance", limit: 128, null: false
    t.string "station_external_id", null: false
    t.datetime "retrieved_at", null: false
    t.datetime "successful_at", null: false
    t.text "snapshot_path", null: false
    t.text "metadata_path", null: false
    t.string "snapshot_sha256", limit: 64, null: false
    t.string "metadata_sha256", limit: 64, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["source_system", "source_instance", "station_external_id", "successful_at"], name: "index_import_runs_on_source_station_success"
  end

  create_table "match_conflicts", charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.bigint "station_id", null: false
    t.bigint "research_activity_id"
    t.string "pathway", limit: 24, null: false
    t.string "source_system", limit: 128, null: false
    t.string "source_instance", limit: 128, null: false
    t.string "external_id", null: false
    t.string "reason", null: false
    t.json "work", null: false
    t.json "existing_output", null: false
    t.json "signals", null: false
    t.datetime "retrieved_at", null: false
    t.datetime "resolved_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index "`station_id`, `source_system`, `source_instance`, `external_id`, (if((`pathway` = _utf8mb4'station'),0,`research_activity_id`))", name: "index_match_conflicts_on_source_and_context", unique: true
    t.index ["research_activity_id"], name: "index_match_conflicts_on_research_activity_id"
    t.index ["station_id"], name: "index_match_conflicts_on_station_id"
    t.check_constraint "`pathway` in (_utf8mb4'station',_utf8mb4'activity')", name: "match_conflicts_pathway"
    t.check_constraint "`reason` in (_utf8mb4'identity_conflict',_utf8mb4'title_conflict')", name: "match_conflicts_reason"
  end

  create_table "match_evidence", charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.bigint "candidate_match_id", null: false
    t.bigint "research_activity_id"
    t.string "pathway", limit: 24, null: false
    t.string "source_system", limit: 128, null: false
    t.string "source_instance", limit: 128, null: false
    t.string "external_id", null: false
    t.datetime "retrieved_at", null: false
    t.json "signals", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index "`candidate_match_id`, `source_system`, `source_instance`, `external_id`, `pathway`, (if((`pathway` = _utf8mb4'activity'),`research_activity_id`,0))", name: "index_match_evidence_on_source_and_context", unique: true
    t.index ["research_activity_id"], name: "index_match_evidence_on_research_activity_id"
    t.check_constraint "(json_type(`signals`) in (_utf8mb4'OBJECT',_utf8mb4'ARRAY')) and (json_length(`signals`) > 0)", name: "match_evidence_signals"
    t.check_constraint "`pathway` in (_utf8mb4'station',_utf8mb4'activity',_utf8mb4'publication_list')", name: "match_evidence_pathway"
  end

  create_table "match_reviews", charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.bigint "candidate_match_id", null: false
    t.bigint "api_client_id"
    t.bigint "original_review_id"
    t.string "event", null: false
    t.bigint "rams_user_id", null: false
    t.string "reviewer_name", null: false
    t.datetime "created_at", null: false
    t.bigint "rams_reserve_id"
    t.bigint "rams_project_id"
    t.string "dismiss_reason"
    t.text "note"
    t.float "score"
    t.string "scoring_version"
    t.json "evidence"
    t.json "suggested_projects"
    t.json "excluded_kinds"
    t.integer "queue_position"
    t.datetime "deferred_at"
    t.index ["api_client_id"], name: "index_match_reviews_on_api_client_id"
    t.index ["candidate_match_id"], name: "index_match_reviews_on_candidate_match_id"
    t.index ["original_review_id"], name: "index_match_reviews_on_original_review_id"
    t.check_constraint "((`event` in (_utf8mb4'confirmed',_utf8mb4'dismissed')) and (`original_review_id` is null) and (`score` is not null) and (`evidence` is not null) and (json_length(`evidence`) > 0)) or ((`event` in (_utf8mb4'dismissal_updated',_utf8mb4'restored')) and (`original_review_id` is not null) and (`score` is null) and (`evidence` is null) and (`scoring_version` is null) and (`suggested_projects` is null) and (`excluded_kinds` is null) and (`queue_position` is null))", name: "match_reviews_event"
    t.check_constraint "(`deferred_at` is null) or ((`event` in (_utf8mb4'confirmed',_utf8mb4'dismissed')) and (`queue_position` is null))", name: "match_reviews_deferral"
    t.check_constraint "(`queue_position` is null) or (`queue_position` > 0)", name: "match_reviews_position"
    t.check_constraint "(`rams_project_id` is null) or ((`event` = _utf8mb4'confirmed') and (`rams_project_id` > 0))", name: "match_reviews_project"
    t.check_constraint "(`rams_user_id` > 0) and ((`rams_reserve_id` is null) or (`rams_reserve_id` > 0))", name: "match_reviews_rams_ids"
  end

  create_table "outputs", charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.string "kind", null: false
    t.text "title"
    t.string "doi"
    t.text "url"
    t.date "published_on"
    t.datetime "retrieved_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "published_year"
    t.index ["doi"], name: "index_outputs_on_doi", unique: true
    t.check_constraint "`kind` in (_utf8mb4'article',_utf8mb4'audio_visual',_utf8mb4'book',_utf8mb4'book_chapter',_utf8mb4'dataset',_utf8mb4'dissertation',_utf8mb4'event',_utf8mb4'image',_utf8mb4'interactive_resource',_utf8mb4'other',_utf8mb4'output_management_plan',_utf8mb4'peer_review',_utf8mb4'physical_object',_utf8mb4'preprint',_utf8mb4'report',_utf8mb4'software',_utf8mb4'sound',_utf8mb4'standard',_utf8mb4'conference_paper')", name: "outputs_kind"
  end

  create_table "people", charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.string "orcid"
    t.string "name", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["orcid"], name: "index_people_on_orcid", unique: true
  end

  create_table "research_activities", charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.string "title"
    t.text "description"
    t.string "activity_type"
    t.string "status"
    t.date "start_date"
    t.date "end_date"
    t.string "discipline"
    t.string "discipline_other"
    t.text "keywords"
    t.text "taxonomic_keywords"
    t.text "thesis_title"
    t.string "course_title"
    t.string "course_number"
    t.datetime "submitted_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
  end

  create_table "source_identifiers", charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.string "record_type", null: false
    t.bigint "record_id", null: false
    t.string "source_system", limit: 128, null: false
    t.string "external_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "source_instance", limit: 128, null: false
    t.bigint "import_run_id"
    t.boolean "activity_person_assignment", default: false, null: false
    t.index ["import_run_id"], name: "index_source_identifiers_on_import_run_id"
    t.index ["record_type", "record_id"], name: "index_source_identifiers_on_record"
    t.index ["source_system", "source_instance", "record_type", "external_id"], name: "index_source_identifiers_on_source_identity", unique: true
  end

  create_table "stations", charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.string "name", null: false
    t.string "short_name"
    t.text "description"
    t.string "ror_id"
    t.string "doi"
    t.decimal "latitude", precision: 10, scale: 6
    t.decimal "longitude", precision: 10, scale: 6
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
  end

  add_foreign_key "activity_people", "people"
  add_foreign_key "activity_people", "research_activities"
  add_foreign_key "activity_stations", "research_activities"
  add_foreign_key "activity_stations", "stations"
  add_foreign_key "candidate_matches", "outputs"
  add_foreign_key "candidate_matches", "stations"
  add_foreign_key "match_conflicts", "research_activities", on_delete: :nullify
  add_foreign_key "match_conflicts", "stations"
  add_foreign_key "match_evidence", "candidate_matches", on_delete: :cascade
  add_foreign_key "match_evidence", "research_activities", on_delete: :nullify
  add_foreign_key "match_reviews", "api_clients"
  add_foreign_key "match_reviews", "candidate_matches"
  add_foreign_key "match_reviews", "match_reviews", column: "original_review_id"
  add_foreign_key "source_identifiers", "import_runs"
end
