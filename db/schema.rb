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

ActiveRecord::Schema[8.1].define(version: 2026_12_21_063720) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "fuzzystrmatch"
  enable_extension "pg_catalog.plpgsql"
  enable_extension "pg_trgm"
  enable_extension "uuid-ossp"

  create_table "active_storage_attachments", force: :cascade do |t|
    t.bigint "blob_id", null: false
    t.datetime "created_at", precision: nil, null: false
    t.string "name", null: false
    t.bigint "record_id", null: false
    t.string "record_type", null: false
    t.index ["blob_id"], name: "index_active_storage_attachments_on_blob_id"
    t.index ["record_type", "record_id", "name", "blob_id"], name: "index_active_storage_attachments_uniqueness", unique: true
  end

  create_table "active_storage_blobs", force: :cascade do |t|
    t.bigint "byte_size", null: false
    t.string "checksum"
    t.string "content_type"
    t.datetime "created_at", precision: nil, null: false
    t.string "filename", null: false
    t.string "key", null: false
    t.text "metadata"
    t.string "service_name", null: false
    t.index ["key"], name: "index_active_storage_blobs_on_key", unique: true
  end

  create_table "active_storage_variant_records", force: :cascade do |t|
    t.bigint "blob_id", null: false
    t.string "variation_digest", null: false
    t.index ["blob_id", "variation_digest"], name: "index_active_storage_variant_records_uniqueness", unique: true
  end

  create_table "aid_stations", id: :serial, force: :cascade do |t|
    t.datetime "created_at", precision: nil, null: false
    t.integer "event_id", null: false
    t.integer "split_id", null: false
    t.datetime "updated_at", precision: nil, null: false
    t.index ["event_id", "split_id"], name: "index_aid_stations_on_event_id_and_split_id", unique: true
    t.index ["split_id"], name: "index_aid_stations_on_split_id"
  end

  create_table "analytics_email_events", force: :cascade do |t|
    t.string "category"
    t.datetime "created_at", null: false
    t.string "email"
    t.string "event"
    t.string "event_type"
    t.string "ip"
    t.string "reason"
    t.string "response"
    t.string "provider_event_id"
    t.string "provider_message_id"
    t.string "smtp_id"
    t.string "status"
    t.datetime "timestamp"
    t.datetime "updated_at", null: false
    t.string "useragent"
    t.string "type", null: false
  end

  create_table "analytics_file_downloads", force: :cascade do |t|
    t.string "byte_size", null: false
    t.datetime "created_at", null: false
    t.string "filename", null: false
    t.string "name", null: false
    t.bigint "record_id", null: false
    t.string "record_type", null: false
    t.datetime "updated_at", null: false
    t.bigint "user_id", null: false
    t.index ["record_type", "record_id"], name: "index_file_downloads_on_record"
    t.index ["user_id"], name: "index_analytics_file_downloads_on_user_id"
  end

  create_table "analytics_sms_inbound_messages", force: :cascade do |t|
    t.string "origination_number", null: false
    t.string "destination_number", null: false
    t.string "message_body", null: false
    t.datetime "received_at", null: false
    t.string "sns_message_id", null: false
    t.string "inbound_message_id"
    t.string "keyword"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["origination_number"], name: "index_analytics_sms_inbound_messages_on_origination_number"
    t.index ["received_at"], name: "index_analytics_sms_inbound_messages_on_received_at"
    t.index ["sns_message_id"], name: "index_analytics_sms_inbound_messages_on_sns_message_id", unique: true
  end

  create_table "api_tokens", force: :cascade do |t|
    t.integer "user_id", null: false
    t.integer "event_group_id"
    t.string "name", null: false
    t.string "token_digest", null: false
    t.string "scopes", default: ["read"], null: false, array: true
    t.datetime "last_used_at"
    t.datetime "expires_at"
    t.datetime "revoked_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["event_group_id"], name: "index_api_tokens_on_event_group_id"
    t.index ["token_digest"], name: "index_api_tokens_on_token_digest", unique: true
    t.index ["user_id"], name: "index_api_tokens_on_user_id"
  end

  create_table "async_tasks", force: :cascade do |t|
    t.string "parent_type", null: false
    t.bigint "parent_id", null: false
    t.bigint "user_id"
    t.string "job_class", null: false
    t.string "context_key"
    t.string "description"
    t.integer "status", default: 0, null: false
    t.text "error_message"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["parent_type", "parent_id", "job_class", "context_key"], name: "index_async_tasks_on_parent_and_job_class_and_context_key"
    t.index ["user_id"], name: "index_async_tasks_on_user_id"
  end

  create_table "connections", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.bigint "destination_id", null: false
    t.string "destination_type", null: false
    t.string "service_identifier", null: false
    t.string "source_id", null: false
    t.string "source_type", null: false
    t.datetime "updated_at", null: false
    t.jsonb "field_mappings", default: [], null: false
    t.index ["destination_type", "destination_id"], name: "index_connections_on_destination"
    t.index ["service_identifier", "source_type", "source_id", "destination_type", "destination_id"], name: "index_connections_on_service_source_and_destination", unique: true
  end

  create_table "course_group_courses", force: :cascade do |t|
    t.bigint "course_group_id", null: false
    t.bigint "course_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["course_group_id"], name: "index_course_group_courses_on_course_group_id"
    t.index ["course_id"], name: "index_course_group_courses_on_course_id"
  end

  create_table "course_groups", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.string "name"
    t.bigint "organization_id", null: false
    t.string "slug"
    t.datetime "updated_at", null: false
    t.index ["organization_id"], name: "index_course_groups_on_organization_id"
  end

  create_table "courses", id: :serial, force: :cascade do |t|
    t.boolean "concealed"
    t.datetime "created_at", precision: nil, null: false
    t.text "description"
    t.string "name", limit: 64, null: false
    t.datetime "next_start_time", precision: nil
    t.bigint "organization_id"
    t.string "slug", null: false
    t.json "track_points"
    t.datetime "updated_at", precision: nil, null: false
    t.index "organization_id, lower((name)::text)", name: "index_courses_on_organization_id_and_lower_name", unique: true
    t.index ["organization_id"], name: "index_courses_on_organization_id"
    t.index ["slug"], name: "index_courses_on_slug", unique: true
  end

  create_table "credentials", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.string "key", null: false
    t.string "service_identifier", null: false
    t.datetime "updated_at", null: false
    t.bigint "user_id", null: false
    t.string "value", null: false
    t.index ["user_id"], name: "index_credentials_on_user_id"
  end

  create_table "crew_passages", force: :cascade do |t|
    t.bigint "gating_location_id", null: false
    t.integer "effort_id", null: false
    t.datetime "passed_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["effort_id"], name: "index_crew_passages_on_effort_id"
    t.index ["gating_location_id", "effort_id"], name: "index_crew_passages_on_gating_location_id_and_effort_id", unique: true
    t.index ["gating_location_id"], name: "index_crew_passages_on_gating_location_id"
  end

  create_table "data_migrations", primary_key: "version", id: :string, force: :cascade do |t|
  end

  create_table "duplicate_person_pairs", force: :cascade do |t|
    t.integer "person_a_id", null: false
    t.integer "person_b_id", null: false
    t.integer "tier", null: false
    t.integer "status", default: 0, null: false
    t.integer "reviewed_by_id"
    t.datetime "reviewed_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.jsonb "evidence_at_review"
    t.index ["person_a_id", "person_b_id"], name: "index_duplicate_person_pairs_on_person_a_id_and_person_b_id", unique: true
    t.index ["person_a_id"], name: "index_duplicate_person_pairs_on_person_a_id"
    t.index ["person_b_id"], name: "index_duplicate_person_pairs_on_person_b_id"
    t.index ["reviewed_by_id"], name: "index_duplicate_person_pairs_on_reviewed_by_id"
    t.index ["status", "tier"], name: "index_duplicate_person_pairs_on_status_and_tier"
    t.check_constraint "person_a_id < person_b_id", name: "duplicate_person_pairs_ordered"
  end

  create_table "effort_segments", id: false, force: :cascade do |t|
    t.integer "begin_bitkey"
    t.integer "begin_split_id"
    t.integer "begin_split_kind"
    t.datetime "begin_time", precision: nil
    t.integer "course_id"
    t.integer "effort_id"
    t.integer "elapsed_seconds"
    t.integer "end_bitkey"
    t.integer "end_split_id"
    t.integer "end_split_kind"
    t.datetime "end_time", precision: nil
    t.integer "lap"
    t.index ["begin_split_id", "begin_bitkey", "end_split_id", "end_bitkey", "effort_id", "lap"], name: "index_effort_segments_on_unique_attributes", unique: true
    t.index ["begin_split_id", "begin_bitkey", "end_split_id", "end_bitkey"], name: "index_effort_segments_on_sub_splits"
    t.index ["begin_split_id", "end_split_id", "elapsed_seconds"], name: "index_effort_segments_on_splits_and_elapsed"
    t.index ["course_id", "begin_split_kind", "end_split_kind"], name: "index_effort_segments_by_course_id_and_split_kind"
    t.index ["course_id"], name: "index_effort_segments_on_course_id"
    t.index ["effort_id"], name: "index_effort_segments_on_effort_id"
    t.index ["elapsed_seconds"], name: "index_effort_segments_on_elapsed_seconds"
  end

  create_table "efforts", id: :serial, force: :cascade do |t|
    t.integer "age"
    t.string "beacon_url"
    t.boolean "beyond_start"
    t.integer "bib_number"
    t.boolean "bib_number_hardcoded"
    t.date "birthdate"
    t.boolean "checked_in", default: false
    t.string "city", limit: 64
    t.string "comments"
    t.integer "completed_laps"
    t.string "country_code", limit: 2
    t.string "country_name"
    t.datetime "created_at", precision: nil, null: false
    t.integer "data_status"
    t.boolean "dropped"
    t.string "email"
    t.string "emergency_contact"
    t.string "emergency_phone"
    t.integer "event_id", null: false
    t.integer "final_split_time_id"
    t.boolean "finished"
    t.string "first_name"
    t.integer "gender"
    t.string "last_name"
    t.bit "overall_performance", limit: 96
    t.integer "person_id"
    t.string "phone"
    t.string "report_url"
    t.datetime "scheduled_start_time", precision: nil
    t.string "slug", null: false
    t.boolean "started"
    t.string "state_code", limit: 64
    t.string "state_name"
    t.boolean "stopped"
    t.integer "stopped_split_time_id"
    t.datetime "synced_at"
    t.string "topic_resource_key"
    t.datetime "updated_at", precision: nil, null: false
    t.string "wave"
    t.index ["event_id"], name: "index_efforts_on_event_id"
    t.index ["person_id"], name: "index_efforts_on_person_id"
    t.index ["slug"], name: "index_efforts_on_slug", unique: true
    t.index ["topic_resource_key"], name: "index_efforts_on_topic_resource_key"
  end

  create_table "event_groups", id: :serial, force: :cascade do |t|
    t.boolean "available_live", default: false
    t.boolean "concealed", default: true
    t.datetime "created_at", precision: nil, null: false
    t.integer "created_by"
    t.integer "data_entry_grouping_strategy", default: 0
    t.string "home_time_zone"
    t.boolean "monitor_pacers", default: false
    t.string "name"
    t.integer "organization_id"
    t.string "slug"
    t.datetime "updated_at", precision: nil, null: false
    t.string "webhook_token"
    t.index ["organization_id"], name: "index_event_groups_on_organization_id"
    t.index ["slug"], name: "index_event_groups_on_slug", unique: true
    t.index ["webhook_token"], name: "index_event_groups_on_webhook_token", unique: true
  end

  create_table "event_series", force: :cascade do |t|
    t.datetime "created_at", precision: nil, null: false
    t.string "name"
    t.bigint "organization_id"
    t.bigint "results_template_id"
    t.integer "scoring_method"
    t.string "slug"
    t.datetime "updated_at", precision: nil, null: false
    t.index ["organization_id"], name: "index_event_series_on_organization_id"
    t.index ["results_template_id"], name: "index_event_series_on_results_template_id"
  end

  create_table "event_series_events", force: :cascade do |t|
    t.datetime "created_at", precision: nil, null: false
    t.bigint "event_id"
    t.bigint "event_series_id"
    t.datetime "updated_at", precision: nil, null: false
    t.index ["event_id"], name: "index_event_series_events_on_event_id"
    t.index ["event_series_id"], name: "index_event_series_events_on_event_series_id"
  end

  create_table "events", id: :serial, force: :cascade do |t|
    t.string "beacon_url"
    t.integer "course_id", null: false
    t.datetime "created_at", precision: nil, null: false
    t.integer "efforts_count", default: 0
    t.integer "event_group_id"
    t.string "historical_name", limit: 64
    t.integer "laps_required"
    t.string "notice_text"
    t.bigint "results_template_id", null: false
    t.datetime "scheduled_start_time", precision: nil
    t.string "short_name"
    t.string "slug", null: false
    t.string "topic_resource_key"
    t.datetime "updated_at", precision: nil, null: false
    t.boolean "use_for_projections", default: true, null: false
    t.index ["course_id"], name: "index_events_on_course_id"
    t.index ["event_group_id", "short_name"], name: "index_events_on_event_group_id_and_short_name", unique: true
    t.index ["event_group_id"], name: "index_events_on_event_group_id"
    t.index ["results_template_id"], name: "index_events_on_results_template_id"
    t.index ["slug"], name: "index_events_on_slug", unique: true
  end

  create_table "export_jobs", force: :cascade do |t|
    t.string "controller_name"
    t.datetime "created_at", null: false
    t.integer "elapsed_time"
    t.string "error_message"
    t.string "resource_class_name"
    t.string "source_url"
    t.string "sql_string"
    t.datetime "started_at"
    t.integer "status"
    t.datetime "updated_at", null: false
    t.bigint "user_id", null: false
    t.index ["user_id"], name: "index_export_jobs_on_user_id"
  end

  create_table "friendly_id_slugs", force: :cascade do |t|
    t.datetime "created_at", precision: nil
    t.string "scope"
    t.string "slug", null: false
    t.integer "sluggable_id", null: false
    t.string "sluggable_type", limit: 50
    t.index ["slug", "sluggable_type", "scope"], name: "index_friendly_id_slugs_on_slug_and_sluggable_type_and_scope", unique: true
    t.index ["slug", "sluggable_type"], name: "index_friendly_id_slugs_on_slug_and_sluggable_type"
    t.index ["sluggable_id"], name: "index_friendly_id_slugs_on_sluggable_id"
    t.index ["sluggable_type"], name: "index_friendly_id_slugs_on_sluggable_type"
  end

  create_table "gating_location_events", force: :cascade do |t|
    t.bigint "gating_location_id", null: false
    t.integer "event_id", null: false
    t.integer "gating_aid_station_id", null: false
    t.integer "target_aid_station_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "default_travel_buffer", default: 30, null: false
    t.boolean "update_release_times", default: true, null: false
    t.index ["event_id"], name: "index_gating_location_events_on_event_id"
    t.index ["gating_aid_station_id"], name: "index_gating_location_events_on_gating_aid_station_id"
    t.index ["gating_location_id", "event_id"], name: "idx_on_gating_location_id_event_id_587c564f97", unique: true
    t.index ["gating_location_id"], name: "index_gating_location_events_on_gating_location_id"
    t.index ["target_aid_station_id"], name: "index_gating_location_events_on_target_aid_station_id"
  end

  create_table "gating_locations", force: :cascade do |t|
    t.integer "event_group_id", null: false
    t.string "name", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["event_group_id", "name"], name: "index_gating_locations_on_event_group_id_and_name", unique: true
    t.index ["event_group_id"], name: "index_gating_locations_on_event_group_id"
  end

  create_table "historical_facts", force: :cascade do |t|
    t.string "address"
    t.date "birthdate"
    t.string "city"
    t.string "comments"
    t.string "country_code"
    t.string "country_name"
    t.datetime "created_at", null: false
    t.string "email"
    t.string "external_id"
    t.string "first_name", null: false
    t.integer "gender", null: false
    t.integer "kind", null: false
    t.string "last_name", null: false
    t.bigint "organization_id", null: false
    t.bigint "person_id"
    t.string "personal_info_hash"
    t.string "phone"
    t.integer "quantity"
    t.string "state_code"
    t.string "state_name"
    t.datetime "updated_at", null: false
    t.integer "year"
    t.index ["last_name", "first_name", "state_code"], name: "index_historical_facts_on_names_and_state_code"
    t.index ["organization_id", "person_id", "kind"], name: "index_historical_facts_uniq_kind", where: "(kind = 3)"
    t.index ["organization_id", "person_id", "year", "kind"], name: "index_historical_facts_uniq_kind_year", where: "(kind = ANY (ARRAY[0, 1, 2, 7, 8, 9, 10, 11]))"
    t.index ["organization_id", "personal_info_hash", "person_id"], name: "index_hf_on_organization_and_hash_and_person"
    t.index ["organization_id", "personal_info_hash"], name: "index_hf_on_organization_and_hash"
    t.index ["organization_id"], name: "index_historical_facts_on_organization_id"
    t.index ["person_id"], name: "index_historical_facts_on_person_id"
    t.index ["personal_info_hash"], name: "index_historical_facts_on_personal_info_hash"
  end

  create_table "import_jobs", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.integer "elapsed_time"
    t.string "error_message"
    t.integer "failed_count"
    t.string "format", null: false
    t.integer "ignored_count"
    t.bigint "parent_id", null: false
    t.string "parent_type", null: false
    t.integer "row_count"
    t.datetime "started_at", precision: nil
    t.integer "status"
    t.integer "succeeded_count"
    t.datetime "updated_at", null: false
    t.bigint "user_id", null: false
    t.index ["parent_type", "parent_id"], name: "index_import_jobs_on_parent"
    t.index ["user_id"], name: "index_import_jobs_on_user_id"
  end

  create_table "lotteries", force: :cascade do |t|
    t.string "calculation_class"
    t.boolean "concealed"
    t.datetime "created_at", null: false
    t.string "name"
    t.bigint "organization_id", null: false
    t.date "scheduled_start_date"
    t.string "slug", null: false
    t.integer "status"
    t.datetime "updated_at", null: false
    t.index ["organization_id"], name: "index_lotteries_on_organization_id"
  end

  create_table "lotteries_entrant_service_details", primary_key: "lottery_entrant_id", force: :cascade do |t|
    t.date "completed_date"
    t.datetime "created_at", null: false
    t.datetime "form_accepted_at"
    t.string "form_accepted_comments"
    t.datetime "form_rejected_at"
    t.string "form_rejected_comments"
    t.datetime "updated_at", null: false
  end

  create_table "lottery_divisions", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.bigint "lottery_id", null: false
    t.integer "maximum_entries", null: false
    t.integer "maximum_wait_list"
    t.string "name"
    t.datetime "updated_at", null: false
    t.index ["lottery_id"], name: "index_lottery_divisions_on_lottery_id"
  end

  create_table "lottery_draws", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.bigint "lottery_division_id", null: false
    t.bigint "lottery_ticket_id", null: false
    t.integer "position"
    t.datetime "updated_at", null: false
    t.index ["lottery_division_id"], name: "index_lottery_draws_on_lottery_division_id"
    t.index ["lottery_ticket_id"], name: "index_lottery_draws_on_lottery_ticket_id", unique: true
  end

  create_table "lottery_entrants", force: :cascade do |t|
    t.date "birthdate"
    t.string "city"
    t.string "country_code"
    t.string "country_name"
    t.datetime "created_at", null: false
    t.datetime "drawn_at"
    t.string "email"
    t.string "external_id"
    t.string "first_name", null: false
    t.integer "gender", null: false
    t.string "last_name", null: false
    t.bigint "lottery_division_id", null: false
    t.integer "number_of_tickets", null: false
    t.bigint "person_id"
    t.string "phone"
    t.boolean "pre_selected", default: false
    t.date "service_completed_date"
    t.string "state_code"
    t.string "state_name"
    t.datetime "updated_at", null: false
    t.boolean "withdrawn", default: false, null: false
    t.index ["lottery_division_id", "drawn_at", "id"], name: "idx_on_lottery_division_id_drawn_at_id_7c10fcfd2d"
    t.index ["lottery_division_id", "first_name", "last_name", "birthdate"], name: "index_lottery_index_on_unique_key_attributes", unique: true
    t.index ["lottery_division_id", "withdrawn", "drawn_at", "id"], name: "idx_on_lottery_division_id_withdrawn_drawn_at_id_d3ba3af925"
    t.index ["lottery_division_id"], name: "index_lottery_entrants_on_lottery_division_id"
    t.index ["person_id"], name: "index_lottery_entrants_on_person_id"
  end

  create_table "lottery_simulation_runs", force: :cascade do |t|
    t.jsonb "context"
    t.datetime "created_at", null: false
    t.integer "elapsed_time"
    t.string "error_message"
    t.integer "failure_count"
    t.bigint "lottery_id", null: false
    t.string "name"
    t.integer "requested_count"
    t.datetime "started_at", precision: nil
    t.integer "status"
    t.integer "success_count"
    t.datetime "updated_at", null: false
    t.index ["lottery_id"], name: "index_lottery_simulation_runs_on_lottery_id"
  end

  create_table "lottery_simulations", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.bigint "lottery_simulation_run_id", null: false
    t.jsonb "results"
    t.integer "ticket_ids", default: [], array: true
    t.datetime "updated_at", null: false
    t.index ["lottery_simulation_run_id"], name: "index_lottery_simulations_on_lottery_simulation_run_id"
  end

  create_table "lottery_tickets", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.bigint "lottery_division_id", null: false
    t.bigint "lottery_entrant_id", null: false
    t.bigint "lottery_id", null: false
    t.integer "reference_number", null: false
    t.datetime "updated_at", null: false
    t.index ["lottery_division_id", "reference_number"], name: "idx_on_lottery_division_id_reference_number_b85e867f0a"
    t.index ["lottery_division_id"], name: "index_lottery_tickets_on_lottery_division_id"
    t.index ["lottery_entrant_id"], name: "index_lottery_tickets_on_lottery_entrant_id"
    t.index ["lottery_id", "reference_number"], name: "index_lottery_tickets_on_lottery_id_and_reference_number", unique: true
    t.index ["lottery_id"], name: "index_lottery_tickets_on_lottery_id"
    t.index ["reference_number"], name: "index_lottery_tickets_on_reference_number"
  end

  create_table "monetary_donations", force: :cascade do |t|
    t.bigint "organization_id", null: false
    t.date "received_on", null: false
    t.decimal "amount", precision: 10, scale: 2, null: false
    t.string "source", null: false
    t.text "note"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["organization_id", "received_on"], name: "index_monetary_donations_on_organization_id_and_received_on"
    t.index ["organization_id"], name: "index_monetary_donations_on_organization_id"
  end

  create_table "notifications", force: :cascade do |t|
    t.integer "bitkey", null: false
    t.datetime "created_at", precision: nil, null: false
    t.integer "distance", null: false
    t.bigint "effort_id", null: false
    t.integer "follower_ids", default: [], array: true
    t.integer "kind"
    t.text "notice_text"
    t.string "subject"
    t.string "topic_resource_key"
    t.datetime "updated_at", precision: nil, null: false
    t.index ["effort_id"], name: "index_notifications_on_effort_id"
  end

  create_table "oauth_access_grants", force: :cascade do |t|
    t.integer "resource_owner_id", null: false
    t.bigint "application_id", null: false
    t.string "token", null: false
    t.integer "expires_in", null: false
    t.text "redirect_uri", null: false
    t.string "scopes", default: "", null: false
    t.string "code_challenge"
    t.string "code_challenge_method"
    t.datetime "created_at", null: false
    t.datetime "revoked_at"
    t.index ["application_id"], name: "index_oauth_access_grants_on_application_id"
    t.index ["resource_owner_id"], name: "index_oauth_access_grants_on_resource_owner_id"
    t.index ["token"], name: "index_oauth_access_grants_on_token", unique: true
  end

  create_table "oauth_access_tokens", force: :cascade do |t|
    t.integer "resource_owner_id"
    t.bigint "application_id", null: false
    t.string "token", null: false
    t.string "refresh_token"
    t.integer "expires_in"
    t.string "scopes"
    t.datetime "created_at", null: false
    t.datetime "revoked_at"
    t.string "previous_refresh_token", default: "", null: false
    t.index ["application_id"], name: "index_oauth_access_tokens_on_application_id"
    t.index ["refresh_token"], name: "index_oauth_access_tokens_on_refresh_token", unique: true
    t.index ["resource_owner_id"], name: "index_oauth_access_tokens_on_resource_owner_id"
    t.index ["token"], name: "index_oauth_access_tokens_on_token", unique: true
  end

  create_table "oauth_applications", force: :cascade do |t|
    t.string "name", null: false
    t.string "uid", null: false
    t.string "secret"
    t.text "redirect_uri", null: false
    t.string "scopes", default: "", null: false
    t.boolean "confidential", default: true, null: false
    t.datetime "metadata_fetched_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["uid"], name: "index_oauth_applications_on_uid", unique: true
  end

  create_table "organizations", id: :serial, force: :cascade do |t|
    t.boolean "concealed", default: true
    t.datetime "created_at", precision: nil, null: false
    t.integer "created_by"
    t.text "description"
    t.date "good_standing_through"
    t.string "name", limit: 64, null: false
    t.string "slug", null: false
    t.datetime "updated_at", precision: nil, null: false
    t.boolean "non_profit", default: false, null: false
    t.index ["slug"], name: "index_organizations_on_slug", unique: true
  end

  create_table "partners", id: :serial, force: :cascade do |t|
    t.string "banner_link"
    t.datetime "created_at", precision: nil, null: false
    t.string "name", null: false
    t.integer "partnerable_id"
    t.string "partnerable_type"
    t.datetime "updated_at", precision: nil, null: false
    t.integer "weight", default: 1, null: false
  end

  create_table "people", id: :serial, force: :cascade do |t|
    t.date "birthdate"
    t.string "city"
    t.boolean "concealed", default: false
    t.string "country_code", limit: 2
    t.string "country_name"
    t.datetime "created_at", precision: nil, null: false
    t.string "email"
    t.string "first_name", limit: 32, null: false
    t.integer "gender", null: false
    t.string "last_name", limit: 64, null: false
    t.string "phone"
    t.string "slug", null: false
    t.string "state_code"
    t.string "state_name"
    t.datetime "updated_at", precision: nil, null: false
    t.integer "user_id"
    t.boolean "hide_age", default: false, null: false
    t.boolean "obscure_name", default: false, null: false
    t.index "regexp_replace(((first_name)::text || (last_name)::text), '[^a-zA-Z0-9]+'::text, ''::text, 'g'::text) gin_trgm_ops", name: "index_people_on_normalized_full_name_trigram", using: :gin
    t.index ["first_name"], name: "index_people_on_first_name_trigram", opclass: :gin_trgm_ops, using: :gin
    t.index ["last_name"], name: "index_people_on_last_name_trigram", opclass: :gin_trgm_ops, using: :gin
    t.index ["slug"], name: "index_people_on_slug", unique: true
    t.index ["user_id"], name: "index_people_on_user_id", unique: true
  end

  create_table "projection_assessment_runs", force: :cascade do |t|
    t.integer "completed_bitkey", null: false
    t.integer "completed_lap", null: false
    t.integer "completed_split_id", null: false
    t.datetime "created_at", null: false
    t.integer "elapsed_time"
    t.string "error_message"
    t.bigint "event_id", null: false
    t.integer "failure_count"
    t.integer "projected_bitkey", null: false
    t.integer "projected_lap", null: false
    t.integer "projected_split_id", null: false
    t.datetime "started_at"
    t.integer "status"
    t.integer "success_count"
    t.datetime "updated_at", null: false
    t.index ["event_id"], name: "index_projection_assessment_runs_on_event_id"
  end

  create_table "projection_assessments", force: :cascade do |t|
    t.datetime "actual"
    t.datetime "created_at", null: false
    t.bigint "effort_id", null: false
    t.datetime "projected_best"
    t.datetime "projected_early"
    t.datetime "projected_late"
    t.bigint "projection_assessment_run_id", null: false
    t.datetime "updated_at", null: false
    t.index ["effort_id"], name: "index_projection_assessments_on_effort_id"
    t.index ["projection_assessment_run_id"], name: "index_projection_assessments_on_projection_assessment_run_id"
  end

  create_table "raw_times", force: :cascade do |t|
    t.datetime "absolute_time", precision: nil
    t.string "bib_number", null: false
    t.integer "bitkey", null: false
    t.datetime "created_at", precision: nil, null: false
    t.integer "created_by"
    t.integer "data_status"
    t.boolean "disassociated_from_effort"
    t.integer "entered_lap"
    t.string "entered_time"
    t.bigint "event_group_id", null: false
    t.integer "matchable_bib_number"
    t.string "parameterized_split_name", null: false
    t.string "remarks"
    t.datetime "reviewed_at", precision: nil
    t.integer "reviewed_by"
    t.integer "sortable_bib_number", null: false
    t.string "source", null: false
    t.string "split_name", null: false
    t.bigint "split_time_id"
    t.boolean "stopped_here", default: false
    t.datetime "updated_at", precision: nil, null: false
    t.boolean "with_pacer", default: false
    t.index ["created_by"], name: "index_raw_times_on_created_by"
    t.index ["event_group_id"], name: "index_raw_times_on_event_group_id"
    t.index ["parameterized_split_name"], name: "index_raw_times_on_parameterized_split_name"
    t.index ["reviewed_by"], name: "index_raw_times_on_reviewed_by"
    t.index ["split_time_id"], name: "index_raw_times_on_split_time_id"
  end

  create_table "results_categories", force: :cascade do |t|
    t.datetime "created_at", precision: nil, null: false
    t.boolean "female"
    t.integer "high_age"
    t.integer "low_age"
    t.boolean "male"
    t.string "name"
    t.boolean "nonbinary", default: false
    t.bigint "organization_id"
    t.string "slug"
    t.datetime "updated_at", precision: nil, null: false
    t.index ["organization_id"], name: "index_results_categories_on_organization_id"
  end

  create_table "results_template_categories", force: :cascade do |t|
    t.datetime "created_at", precision: nil, null: false
    t.boolean "fixed_position"
    t.integer "position"
    t.bigint "results_category_id"
    t.bigint "results_template_id"
    t.datetime "updated_at", precision: nil, null: false
    t.index ["results_category_id"], name: "index_results_template_categories_on_results_category_id"
    t.index ["results_template_id"], name: "index_results_template_categories_on_results_template_id"
  end

  create_table "results_templates", force: :cascade do |t|
    t.integer "aggregation_method"
    t.datetime "created_at", precision: nil, null: false
    t.string "name"
    t.bigint "organization_id"
    t.integer "podium_size"
    t.integer "point_system", default: [], array: true
    t.string "slug", null: false
    t.datetime "updated_at", precision: nil, null: false
    t.index ["organization_id"], name: "index_results_templates_on_organization_id"
  end

  create_table "shortened_urls", id: :serial, force: :cascade do |t|
    t.string "category"
    t.datetime "created_at", precision: nil
    t.datetime "expires_at", precision: nil
    t.integer "owner_id"
    t.string "owner_type", limit: 20
    t.string "unique_key", limit: 10, null: false
    t.datetime "updated_at", precision: nil
    t.text "url", null: false
    t.integer "use_count", default: 0, null: false
    t.index ["category"], name: "index_shortened_urls_on_category"
    t.index ["owner_id", "owner_type"], name: "index_shortened_urls_on_owner_id_and_owner_type"
    t.index ["unique_key"], name: "index_shortened_urls_on_unique_key", unique: true
    t.index ["url"], name: "index_shortened_urls_on_url"
  end

  create_table "solid_cable_messages", force: :cascade do |t|
    t.binary "channel", null: false
    t.bigint "channel_hash", null: false
    t.datetime "created_at", null: false
    t.binary "payload", null: false
    t.index ["channel"], name: "index_solid_cable_messages_on_channel"
    t.index ["channel_hash"], name: "index_solid_cable_messages_on_channel_hash"
    t.index ["created_at"], name: "index_solid_cable_messages_on_created_at"
  end

  create_table "solid_cache_dashboard_events", force: :cascade do |t|
    t.string "event_type", null: false
    t.bigint "key_hash", null: false
    t.string "key_string"
    t.integer "byte_size"
    t.float "duration"
    t.datetime "created_at", null: false
    t.index ["created_at"], name: "index_solid_cache_dashboard_events_on_created_at"
    t.index ["event_type"], name: "index_solid_cache_dashboard_events_on_event_type"
    t.index ["key_hash"], name: "index_solid_cache_dashboard_events_on_key_hash"
  end

  create_table "solid_cache_entries", force: :cascade do |t|
    t.binary "key", null: false
    t.binary "value", null: false
    t.datetime "created_at", null: false
    t.bigint "key_hash", null: false
    t.integer "byte_size", null: false
    t.index ["byte_size"], name: "index_solid_cache_entries_on_byte_size"
    t.index ["key_hash", "byte_size"], name: "index_solid_cache_entries_on_key_hash_and_byte_size"
    t.index ["key_hash"], name: "index_solid_cache_entries_on_key_hash", unique: true
  end

  create_table "solid_queue_blocked_executions", force: :cascade do |t|
    t.string "concurrency_key", null: false
    t.datetime "created_at", null: false
    t.datetime "expires_at", null: false
    t.bigint "job_id", null: false
    t.integer "priority", default: 0, null: false
    t.string "queue_name", null: false
    t.index ["concurrency_key", "priority", "job_id"], name: "index_solid_queue_blocked_executions_for_release"
    t.index ["expires_at", "concurrency_key"], name: "index_solid_queue_blocked_executions_for_maintenance"
    t.index ["job_id"], name: "index_solid_queue_blocked_executions_on_job_id", unique: true
  end

  create_table "solid_queue_claimed_executions", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.bigint "job_id", null: false
    t.bigint "process_id"
    t.index ["job_id"], name: "index_solid_queue_claimed_executions_on_job_id", unique: true
    t.index ["process_id", "job_id"], name: "index_solid_queue_claimed_executions_on_process_id_and_job_id"
  end

  create_table "solid_queue_failed_executions", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.text "error"
    t.bigint "job_id", null: false
    t.index ["job_id"], name: "index_solid_queue_failed_executions_on_job_id", unique: true
  end

  create_table "solid_queue_jobs", force: :cascade do |t|
    t.string "active_job_id"
    t.text "arguments"
    t.string "class_name", null: false
    t.string "concurrency_key"
    t.datetime "created_at", null: false
    t.datetime "finished_at"
    t.integer "priority", default: 0, null: false
    t.string "queue_name", null: false
    t.datetime "scheduled_at"
    t.datetime "updated_at", null: false
    t.index ["active_job_id"], name: "index_solid_queue_jobs_on_active_job_id"
    t.index ["class_name"], name: "index_solid_queue_jobs_on_class_name"
    t.index ["finished_at"], name: "index_solid_queue_jobs_on_finished_at"
    t.index ["queue_name", "finished_at"], name: "index_solid_queue_jobs_for_filtering"
    t.index ["scheduled_at", "finished_at"], name: "index_solid_queue_jobs_for_alerting"
  end

  create_table "solid_queue_pauses", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.string "queue_name", null: false
    t.index ["queue_name"], name: "index_solid_queue_pauses_on_queue_name", unique: true
  end

  create_table "solid_queue_processes", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.string "hostname"
    t.string "kind", null: false
    t.datetime "last_heartbeat_at", null: false
    t.text "metadata"
    t.string "name", null: false
    t.integer "pid", null: false
    t.bigint "supervisor_id"
    t.index ["last_heartbeat_at"], name: "index_solid_queue_processes_on_last_heartbeat_at"
    t.index ["name", "supervisor_id"], name: "index_solid_queue_processes_on_name_and_supervisor_id", unique: true
    t.index ["supervisor_id"], name: "index_solid_queue_processes_on_supervisor_id"
  end

  create_table "solid_queue_ready_executions", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.bigint "job_id", null: false
    t.integer "priority", default: 0, null: false
    t.string "queue_name", null: false
    t.index ["job_id"], name: "index_solid_queue_ready_executions_on_job_id", unique: true
    t.index ["priority", "job_id"], name: "index_solid_queue_poll_all"
    t.index ["queue_name", "priority", "job_id"], name: "index_solid_queue_poll_by_queue"
  end

  create_table "solid_queue_recurring_executions", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.bigint "job_id", null: false
    t.datetime "run_at", null: false
    t.string "task_key", null: false
    t.index ["job_id"], name: "index_solid_queue_recurring_executions_on_job_id", unique: true
    t.index ["task_key", "run_at"], name: "index_solid_queue_recurring_executions_on_task_key_and_run_at", unique: true
  end

  create_table "solid_queue_recurring_tasks", force: :cascade do |t|
    t.text "arguments"
    t.string "class_name"
    t.string "command", limit: 2048
    t.datetime "created_at", null: false
    t.text "description"
    t.string "key", null: false
    t.integer "priority", default: 0
    t.string "queue_name"
    t.string "schedule", null: false
    t.boolean "static", default: true, null: false
    t.datetime "updated_at", null: false
    t.index ["key"], name: "index_solid_queue_recurring_tasks_on_key", unique: true
    t.index ["static"], name: "index_solid_queue_recurring_tasks_on_static"
  end

  create_table "solid_queue_scheduled_executions", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.bigint "job_id", null: false
    t.integer "priority", default: 0, null: false
    t.string "queue_name", null: false
    t.datetime "scheduled_at", null: false
    t.index ["job_id"], name: "index_solid_queue_scheduled_executions_on_job_id", unique: true
    t.index ["scheduled_at", "priority", "job_id"], name: "index_solid_queue_dispatch_all"
  end

  create_table "solid_queue_semaphores", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.datetime "expires_at", null: false
    t.string "key", null: false
    t.datetime "updated_at", null: false
    t.integer "value", default: 1, null: false
    t.index ["expires_at"], name: "index_solid_queue_semaphores_on_expires_at"
    t.index ["key", "value"], name: "index_solid_queue_semaphores_on_key_and_value"
    t.index ["key"], name: "index_solid_queue_semaphores_on_key", unique: true
  end

  create_table "split_times", id: :serial, force: :cascade do |t|
    t.datetime "absolute_time", precision: nil, null: false
    t.datetime "created_at", precision: nil, null: false
    t.integer "data_status"
    t.integer "effort_id", null: false
    t.float "elapsed_seconds"
    t.integer "lap", null: false
    t.boolean "pacer"
    t.string "remarks"
    t.integer "split_id", null: false
    t.boolean "stopped_here", default: false
    t.integer "sub_split_bitkey", null: false
    t.datetime "updated_at", precision: nil, null: false
    t.string "status_reason"
    t.index ["effort_id", "lap", "split_id", "sub_split_bitkey"], name: "index_split_times_on_effort_id_and_time_point", unique: true
    t.index ["effort_id"], name: "index_split_times_on_effort_id"
    t.index ["lap", "split_id", "sub_split_bitkey"], name: "index_split_times_on_time_point"
    t.index ["split_id"], name: "index_split_times_on_split_id"
    t.index ["sub_split_bitkey"], name: "index_split_times_on_sub_split_bitkey"
  end

  create_table "splits", id: :serial, force: :cascade do |t|
    t.string "base_name", null: false
    t.integer "course_id", null: false
    t.datetime "created_at", precision: nil, null: false
    t.string "description"
    t.integer "distance_from_start", null: false
    t.float "elevation"
    t.integer "kind", null: false
    t.decimal "latitude", precision: 9, scale: 6
    t.decimal "longitude", precision: 9, scale: 6
    t.string "parameterized_base_name", null: false
    t.string "slug", null: false
    t.integer "sub_split_bitmap", default: 1
    t.datetime "updated_at", precision: nil, null: false
    t.float "vert_gain_from_start"
    t.float "vert_loss_from_start"
    t.index ["base_name", "course_id"], name: "index_splits_on_base_name_and_course_id", unique: true
    t.index ["course_id"], name: "index_splits_on_course_id"
    t.index ["parameterized_base_name", "course_id"], name: "index_splits_on_parameterized_base_name_and_course_id", unique: true
    t.index ["parameterized_base_name"], name: "index_splits_on_parameterized_base_name"
    t.index ["slug"], name: "index_splits_on_slug", unique: true
  end

  create_table "stewardships", id: :serial, force: :cascade do |t|
    t.datetime "created_at", precision: nil, null: false
    t.integer "level", default: 0
    t.integer "organization_id", null: false
    t.datetime "updated_at", precision: nil, null: false
    t.integer "user_id", null: false
    t.index ["organization_id"], name: "index_stewardships_on_organization_id"
    t.index ["user_id", "organization_id"], name: "index_stewardships_on_user_id_and_organization_id", unique: true
    t.index ["user_id"], name: "index_stewardships_on_user_id"
  end

  create_table "subscriptions", id: :serial, force: :cascade do |t|
    t.datetime "created_at", precision: nil, null: false
    t.string "endpoint"
    t.integer "protocol", default: 0, null: false
    t.string "resource_key"
    t.bigint "subscribable_id"
    t.string "subscribable_type"
    t.datetime "updated_at", precision: nil, null: false
    t.integer "user_id", null: false
    t.index ["resource_key"], name: "index_subscriptions_on_resource_key"
    t.index ["subscribable_type", "subscribable_id"], name: "index_subscriptions_on_subscribable_type_and_subscribable_id"
    t.index ["user_id", "subscribable_type", "subscribable_id", "protocol", "endpoint"], name: "index_subscriptions_on_unique_fields_with_endpoint", unique: true
    t.index ["user_id"], name: "index_subscriptions_on_user_id"
  end

  create_table "users", id: :serial, force: :cascade do |t|
    t.datetime "confirmation_sent_at", precision: nil
    t.string "confirmation_token"
    t.datetime "confirmed_at", precision: nil
    t.datetime "created_at", precision: nil, null: false
    t.datetime "current_sign_in_at", precision: nil
    t.string "current_sign_in_ip"
    t.string "email", default: "", null: false
    t.string "encrypted_password", default: "", null: false
    t.datetime "exports_viewed_at"
    t.string "first_name", limit: 64, null: false
    t.string "http_endpoint"
    t.string "https_endpoint"
    t.string "last_name", limit: 64, null: false
    t.datetime "last_sign_in_at", precision: nil
    t.string "last_sign_in_ip"
    t.string "phone"
    t.datetime "phone_confirmation_sent_at", precision: nil
    t.string "phone_confirmation_token"
    t.datetime "phone_confirmed_at", precision: nil
    t.integer "pref_distance_unit", default: 0, null: false
    t.integer "pref_elevation_unit", default: 0, null: false
    t.string "provider"
    t.datetime "remember_created_at", precision: nil
    t.datetime "reset_password_sent_at", precision: nil
    t.string "reset_password_token"
    t.integer "role"
    t.integer "sign_in_count", default: 0, null: false
    t.string "slug", null: false
    t.string "uid"
    t.string "unconfirmed_email"
    t.datetime "updated_at", precision: nil, null: false
    t.datetime "sms_carrier_opted_out_at"
    t.index ["confirmation_token"], name: "index_users_on_confirmation_token", unique: true
    t.index ["email"], name: "index_users_on_email", unique: true
    t.index ["reset_password_token"], name: "index_users_on_reset_password_token", unique: true
    t.index ["slug"], name: "index_users_on_slug", unique: true
    t.index ["sms_carrier_opted_out_at"], name: "index_users_on_sms_carrier_opted_out_at"
  end

  create_table "versions", force: :cascade do |t|
    t.datetime "created_at", precision: nil
    t.string "event", null: false
    t.bigint "item_id", null: false
    t.string "item_type", null: false
    t.json "object"
    t.json "object_changes"
    t.string "whodunnit"
    t.index ["item_type", "item_id"], name: "index_versions_on_item_type_and_item_id"
  end

  add_foreign_key "active_storage_attachments", "active_storage_blobs", column: "blob_id"
  add_foreign_key "active_storage_variant_records", "active_storage_blobs", column: "blob_id"
  add_foreign_key "aid_stations", "events"
  add_foreign_key "aid_stations", "splits"
  add_foreign_key "analytics_file_downloads", "users"
  add_foreign_key "api_tokens", "event_groups", on_delete: :cascade
  add_foreign_key "api_tokens", "users", on_delete: :cascade
  add_foreign_key "course_group_courses", "course_groups"
  add_foreign_key "course_group_courses", "courses"
  add_foreign_key "course_groups", "organizations"
  add_foreign_key "courses", "organizations"
  add_foreign_key "credentials", "users"
  add_foreign_key "crew_passages", "efforts"
  add_foreign_key "crew_passages", "gating_locations"
  add_foreign_key "duplicate_person_pairs", "people", column: "person_a_id", on_delete: :cascade
  add_foreign_key "duplicate_person_pairs", "people", column: "person_b_id", on_delete: :cascade
  add_foreign_key "duplicate_person_pairs", "users", column: "reviewed_by_id", on_delete: :nullify
  add_foreign_key "efforts", "events"
  add_foreign_key "efforts", "people"
  add_foreign_key "event_groups", "organizations"
  add_foreign_key "event_series", "organizations"
  add_foreign_key "event_series", "results_templates"
  add_foreign_key "event_series_events", "event_series"
  add_foreign_key "event_series_events", "events"
  add_foreign_key "events", "courses"
  add_foreign_key "events", "event_groups"
  add_foreign_key "export_jobs", "users"
  add_foreign_key "gating_location_events", "aid_stations", column: "gating_aid_station_id"
  add_foreign_key "gating_location_events", "aid_stations", column: "target_aid_station_id"
  add_foreign_key "gating_location_events", "events"
  add_foreign_key "gating_location_events", "gating_locations"
  add_foreign_key "gating_locations", "event_groups"
  add_foreign_key "historical_facts", "organizations"
  add_foreign_key "historical_facts", "people"
  add_foreign_key "import_jobs", "users"
  add_foreign_key "lotteries", "organizations"
  add_foreign_key "lottery_divisions", "lotteries"
  add_foreign_key "lottery_draws", "lottery_divisions"
  add_foreign_key "lottery_draws", "lottery_tickets"
  add_foreign_key "lottery_entrants", "lottery_divisions"
  add_foreign_key "lottery_entrants", "people"
  add_foreign_key "lottery_simulation_runs", "lotteries"
  add_foreign_key "lottery_simulations", "lottery_simulation_runs"
  add_foreign_key "lottery_tickets", "lotteries"
  add_foreign_key "lottery_tickets", "lottery_entrants"
  add_foreign_key "monetary_donations", "organizations"
  add_foreign_key "notifications", "efforts"
  add_foreign_key "oauth_access_grants", "oauth_applications", column: "application_id", on_delete: :cascade
  add_foreign_key "oauth_access_grants", "users", column: "resource_owner_id", on_delete: :cascade
  add_foreign_key "oauth_access_tokens", "oauth_applications", column: "application_id", on_delete: :cascade
  add_foreign_key "oauth_access_tokens", "users", column: "resource_owner_id", on_delete: :cascade
  add_foreign_key "people", "users"
  add_foreign_key "projection_assessment_runs", "events"
  add_foreign_key "projection_assessments", "efforts"
  add_foreign_key "projection_assessments", "projection_assessment_runs"
  add_foreign_key "raw_times", "event_groups"
  add_foreign_key "raw_times", "split_times"
  add_foreign_key "raw_times", "users", column: "created_by", on_delete: :nullify
  add_foreign_key "raw_times", "users", column: "reviewed_by", on_delete: :nullify
  add_foreign_key "results_categories", "organizations"
  add_foreign_key "results_template_categories", "results_categories"
  add_foreign_key "results_template_categories", "results_templates"
  add_foreign_key "results_templates", "organizations"
  add_foreign_key "solid_queue_blocked_executions", "solid_queue_jobs", column: "job_id", on_delete: :cascade
  add_foreign_key "solid_queue_claimed_executions", "solid_queue_jobs", column: "job_id", on_delete: :cascade
  add_foreign_key "solid_queue_failed_executions", "solid_queue_jobs", column: "job_id", on_delete: :cascade
  add_foreign_key "solid_queue_ready_executions", "solid_queue_jobs", column: "job_id", on_delete: :cascade
  add_foreign_key "solid_queue_recurring_executions", "solid_queue_jobs", column: "job_id", on_delete: :cascade
  add_foreign_key "solid_queue_scheduled_executions", "solid_queue_jobs", column: "job_id", on_delete: :cascade
  add_foreign_key "split_times", "efforts"
  add_foreign_key "split_times", "splits"
  add_foreign_key "splits", "courses"
  add_foreign_key "stewardships", "organizations"
  add_foreign_key "stewardships", "users"
  add_foreign_key "subscriptions", "users"

  create_function :pg_search_dmetaphone, sql_definition: <<-'SQL'
      CREATE OR REPLACE FUNCTION public.pg_search_dmetaphone(text)
       RETURNS text
       LANGUAGE sql
       IMMUTABLE STRICT
      AS $function$
      SELECT array_to_string(ARRAY(SELECT dmetaphone(unnest(regexp_split_to_array($1, E' +')))), ' ')
      $function$
  SQL

  create_view "best_effort_segments", sql_definition: <<-SQL
      SELECT es.effort_id,
      e.event_id,
      e.first_name,
      e.last_name,
      e.bib_number,
      e.city,
      e.state_code,
      e.country_code,
      e.age,
      e.gender,
      e.slug,
      e.person_id,
      concat(e.gender, ':', ((e.age / 10) * 10)) AS age_group,
      es.begin_split_id,
      es.begin_bitkey,
      es.begin_split_kind,
      es.end_split_id,
      es.end_bitkey,
      es.end_split_kind,
      es.lap,
      es.begin_time,
      es.elapsed_seconds,
      eg.home_time_zone,
      es.course_id,
      (ev.laps_required <> 1) AS multiple_laps,
      (e.completed_laps >= ev.laps_required) AS finished,
      ((es.begin_split_kind = 0) AND (es.end_split_kind = 1)) AS full_course,
      c.name AS course_name
     FROM ((((efforts e
       JOIN effort_segments es ON ((es.effort_id = e.id)))
       JOIN events ev ON ((ev.id = e.event_id)))
       JOIN event_groups eg ON ((eg.id = ev.event_group_id)))
       JOIN courses c ON ((c.id = ev.course_id)));
  SQL
  create_view "course_group_finishers", sql_definition: <<-SQL
      SELECT ((cg.id || ':'::text) || p.id) AS id,
      p.id AS person_id,
      p.first_name,
      p.last_name,
      p.gender,
      p.city,
      p.state_code,
      p.country_code,
      p.state_name,
      p.country_name,
      p.slug,
      cg.id AS course_group_id,
      count(e.id) AS finish_count
     FROM ((((((course_groups cg
       JOIN course_group_courses cgc ON ((cgc.course_group_id = cg.id)))
       JOIN courses c ON ((c.id = cgc.course_id)))
       JOIN events e ON ((e.course_id = c.id)))
       JOIN event_groups eg ON ((e.event_group_id = eg.id)))
       JOIN efforts ef ON ((ef.event_id = e.id)))
       JOIN people p ON ((ef.person_id = p.id)))
    WHERE ((ef.finished = true) AND (eg.concealed = false))
    GROUP BY cg.id, p.id;
  SQL
  create_view "lotteries_calculations_bear_2027s", sql_definition: <<-SQL
      WITH applicants AS (
           SELECT historical_facts.organization_id,
              historical_facts.person_id,
              any_value(historical_facts.external_id) AS external_id,
              any_value(historical_facts.gender) AS gender
             FROM historical_facts
            WHERE ((historical_facts.kind = 11) AND (historical_facts.year = 2026))
            GROUP BY historical_facts.organization_id, historical_facts.person_id
          ), bear_efforts AS (
           SELECT event_groups.organization_id,
              efforts.person_id,
              EXTRACT(year FROM events.scheduled_start_time) AS year,
              efforts.started,
              efforts.finished
             FROM ((efforts
               JOIN events ON ((events.id = efforts.event_id)))
               JOIN event_groups ON ((event_groups.id = events.event_group_id)))
            WHERE ((event_groups.organization_id, efforts.person_id) IN ( SELECT applicants.organization_id,
                      applicants.person_id
                     FROM applicants))
          ), finishers AS (
           SELECT DISTINCT bear_efforts.organization_id,
              bear_efforts.person_id
             FROM bear_efforts
            WHERE bear_efforts.finished
          ), starters_2026 AS (
           SELECT DISTINCT bear_efforts.organization_id,
              bear_efforts.person_id
             FROM bear_efforts
            WHERE (bear_efforts.started AND (bear_efforts.year = (2026)::numeric))
          ), applicants_2025 AS (
           SELECT DISTINCT historical_facts.organization_id,
              historical_facts.person_id
             FROM historical_facts
            WHERE ((historical_facts.kind = 11) AND (historical_facts.year = 2025) AND (historical_facts.person_id IS NOT NULL))
          ), all_flags AS (
           SELECT applicants.organization_id,
              applicants.person_id,
              applicants.external_id,
              applicants.gender,
              (finishers.person_id IS NOT NULL) AS finisher,
              (applicants_2025.person_id IS NOT NULL) AS applied_2026_lottery,
              (starters_2026.person_id IS NOT NULL) AS started_2026
             FROM (((applicants
               LEFT JOIN finishers USING (organization_id, person_id))
               LEFT JOIN applicants_2025 USING (organization_id, person_id))
               LEFT JOIN starters_2026 USING (organization_id, person_id))
          )
   SELECT row_number() OVER (ORDER BY organization_id, person_id) AS id,
      organization_id,
      person_id,
      external_id,
      gender,
      'General Lottery'::text AS division,
      finisher,
      applied_2026_lottery,
      started_2026,
      (
          CASE
              WHEN finisher THEN 2
              ELSE 1
          END *
          CASE
              WHEN (applied_2026_lottery AND (NOT started_2026)) THEN 2
              ELSE 1
          END) AS ticket_count
     FROM all_flags;
  SQL
  create_view "lotteries_calculations_hardrock_2025s", sql_definition: <<-SQL
      WITH applicants AS (
           SELECT historical_facts.organization_id,
              historical_facts.person_id,
              any_value(historical_facts.external_id) AS external_id,
              any_value(historical_facts.gender) AS gender,
              COALESCE(bool_or(((event_groups.organization_id = historical_facts.organization_id) AND (efforts.finished OR (efforts.started AND (EXTRACT(year FROM events.scheduled_start_time) < (2021)::numeric))))), false) AS finisher
             FROM (((historical_facts
               LEFT JOIN efforts ON ((efforts.person_id = historical_facts.person_id)))
               LEFT JOIN events ON ((events.id = efforts.event_id)))
               LEFT JOIN event_groups ON ((event_groups.id = events.event_group_id)))
            WHERE ((historical_facts.kind = 11) AND (historical_facts.year = 2024))
            GROUP BY historical_facts.organization_id, historical_facts.person_id
          ), last_start_year AS (
           SELECT event_groups.organization_id,
              efforts.person_id,
              max(EXTRACT(year FROM events.scheduled_start_time)) AS year
             FROM ((efforts
               JOIN events ON ((events.id = efforts.event_id)))
               JOIN event_groups ON ((event_groups.id = events.event_group_id)))
            WHERE efforts.started
            GROUP BY event_groups.organization_id, efforts.person_id
            ORDER BY efforts.person_id
          ), dns_since_last_start_count AS (
           SELECT historical_facts.organization_id,
              historical_facts.person_id,
              count(*) AS dns_since_last_start_count
             FROM (historical_facts
               LEFT JOIN last_start_year USING (organization_id, person_id))
            WHERE ((historical_facts.kind = 0) AND (historical_facts.year < 2025) AND ((historical_facts.year)::numeric > COALESCE(last_start_year.year, (0)::numeric)))
            GROUP BY historical_facts.organization_id, historical_facts.person_id
          ), last_reset_year AS (
           SELECT event_groups.organization_id,
              efforts.person_id,
              max(EXTRACT(year FROM events.scheduled_start_time)) AS year
             FROM ((efforts
               JOIN events ON ((events.id = efforts.event_id)))
               JOIN event_groups ON ((event_groups.id = events.event_group_id)))
            WHERE (efforts.finished OR (efforts.started AND (EXTRACT(year FROM events.scheduled_start_time) > (2022)::numeric)))
            GROUP BY event_groups.organization_id, efforts.person_id
          ), dns_since_last_reset_count AS (
           SELECT historical_facts.organization_id,
              historical_facts.person_id,
              count(*) AS dns_since_last_reset_count
             FROM (historical_facts
               LEFT JOIN last_reset_year USING (organization_id, person_id))
            WHERE ((historical_facts.kind = 0) AND (historical_facts.year < 2025) AND ((historical_facts.year)::numeric > COALESCE(last_reset_year.year, (0)::numeric)))
            GROUP BY historical_facts.organization_id, historical_facts.person_id
          ), finish_year_count AS (
           SELECT event_groups.organization_id,
              efforts.person_id,
              count(*) AS finish_year_count
             FROM ((efforts
               JOIN events ON ((events.id = efforts.event_id)))
               JOIN event_groups ON ((event_groups.id = events.event_group_id)))
            WHERE (efforts.finished AND (EXTRACT(year FROM events.scheduled_start_time) < (2025)::numeric))
            GROUP BY event_groups.organization_id, efforts.person_id
          ), vmulti_year_count AS (
           SELECT historical_facts.organization_id,
              historical_facts.person_id,
              historical_facts.quantity AS vmulti_year_count
             FROM historical_facts
            WHERE (historical_facts.kind = 3)
          ), volunteer_year_count AS (
           SELECT historical_facts.organization_id,
              historical_facts.person_id,
              count(DISTINCT historical_facts.year) AS volunteer_year_count
             FROM historical_facts
            WHERE ((historical_facts.kind = ANY (ARRAY[1, 2])) AND (historical_facts.year < 2025))
            GROUP BY historical_facts.organization_id, historical_facts.person_id
          ), major_volunteer_year_count AS (
           SELECT historical_facts.organization_id,
              historical_facts.person_id,
              count(*) AS major_volunteer_year_count
             FROM historical_facts
            WHERE ((historical_facts.kind = 2) AND (historical_facts.year = 2024))
            GROUP BY historical_facts.organization_id, historical_facts.person_id
          ), all_counts AS (
           SELECT applicants.organization_id,
              applicants.person_id,
              applicants.external_id,
              applicants.finisher,
              applicants.gender,
              (
                  CASE
                      WHEN applicants.finisher THEN COALESCE(dns_since_last_start_count.dns_since_last_start_count, (0)::bigint)
                      ELSE COALESCE(dns_since_last_reset_count.dns_since_last_reset_count, (0)::bigint)
                  END)::integer AS dns_ticket_count,
              (COALESCE(finish_year_count.finish_year_count, (0)::bigint))::integer AS finish_ticket_count,
              (((COALESCE(volunteer_year_count.volunteer_year_count, (0)::bigint) + COALESCE(vmulti_year_count.vmulti_year_count, 0)) / 5))::integer AS volunteer_ticket_count,
              (COALESCE(major_volunteer_year_count.major_volunteer_year_count, (0)::bigint))::integer AS volunteer_major_ticket_count
             FROM ((((((applicants
               LEFT JOIN dns_since_last_start_count USING (organization_id, person_id))
               LEFT JOIN dns_since_last_reset_count USING (organization_id, person_id))
               LEFT JOIN finish_year_count USING (organization_id, person_id))
               LEFT JOIN vmulti_year_count USING (organization_id, person_id))
               LEFT JOIN volunteer_year_count USING (organization_id, person_id))
               LEFT JOIN major_volunteer_year_count USING (organization_id, person_id))
          )
   SELECT row_number() OVER () AS id,
      organization_id,
      person_id,
      external_id,
      gender,
      finisher,
          CASE
              WHEN ((gender = 0) AND finisher) THEN 'Male Finishers'::text
              WHEN (gender = 0) THEN 'Male Nevers'::text
              WHEN finisher THEN 'Female Finishers'::text
              ELSE 'Female Nevers'::text
          END AS division,
      dns_ticket_count,
      finish_ticket_count,
      volunteer_ticket_count,
      volunteer_major_ticket_count,
      (
          CASE
              WHEN finisher THEN (((((dns_ticket_count + finish_ticket_count) + volunteer_ticket_count) + volunteer_major_ticket_count) + 1))::double precision
              ELSE pow((2)::double precision, (((dns_ticket_count + volunteer_ticket_count) + volunteer_major_ticket_count))::double precision)
          END)::integer AS ticket_count
     FROM all_counts;
  SQL
  create_view "lotteries_calculations_hardrock_2026s", sql_definition: <<-SQL
      WITH applicants AS (
           SELECT historical_facts.organization_id,
              historical_facts.person_id,
              any_value(historical_facts.external_id) AS external_id,
              any_value(historical_facts.gender) AS gender,
              COALESCE(bool_or(((event_groups.organization_id = historical_facts.organization_id) AND (efforts.finished OR (efforts.started AND (EXTRACT(year FROM events.scheduled_start_time) < (2021)::numeric))))), false) AS finisher
             FROM (((historical_facts
               LEFT JOIN efforts ON ((efforts.person_id = historical_facts.person_id)))
               LEFT JOIN events ON ((events.id = efforts.event_id)))
               LEFT JOIN event_groups ON ((event_groups.id = events.event_group_id)))
            WHERE ((historical_facts.kind = 11) AND (historical_facts.year = 2025))
            GROUP BY historical_facts.organization_id, historical_facts.person_id
          ), last_start_year AS (
           SELECT event_groups.organization_id,
              efforts.person_id,
              max(EXTRACT(year FROM events.scheduled_start_time)) AS year
             FROM ((efforts
               JOIN events ON ((events.id = efforts.event_id)))
               JOIN event_groups ON ((event_groups.id = events.event_group_id)))
            WHERE efforts.started
            GROUP BY event_groups.organization_id, efforts.person_id
            ORDER BY efforts.person_id
          ), dns_since_last_start_count AS (
           SELECT historical_facts.organization_id,
              historical_facts.person_id,
              count(*) AS dns_since_last_start_count
             FROM (historical_facts
               LEFT JOIN last_start_year USING (organization_id, person_id))
            WHERE ((historical_facts.kind = 0) AND (historical_facts.year < 2026) AND ((historical_facts.year)::numeric > COALESCE(last_start_year.year, (0)::numeric)))
            GROUP BY historical_facts.organization_id, historical_facts.person_id
          ), last_reset_year AS (
           SELECT event_groups.organization_id,
              efforts.person_id,
              max(EXTRACT(year FROM events.scheduled_start_time)) AS year
             FROM ((efforts
               JOIN events ON ((events.id = efforts.event_id)))
               JOIN event_groups ON ((event_groups.id = events.event_group_id)))
            WHERE (efforts.finished OR (efforts.started AND (EXTRACT(year FROM events.scheduled_start_time) > (2022)::numeric)))
            GROUP BY event_groups.organization_id, efforts.person_id
          ), dns_since_last_reset_count AS (
           SELECT historical_facts.organization_id,
              historical_facts.person_id,
              count(*) AS dns_since_last_reset_count
             FROM (historical_facts
               LEFT JOIN last_reset_year USING (organization_id, person_id))
            WHERE ((historical_facts.kind = 0) AND (historical_facts.year < 2026) AND ((historical_facts.year)::numeric > COALESCE(last_reset_year.year, (0)::numeric)))
            GROUP BY historical_facts.organization_id, historical_facts.person_id
          ), finish_year_count AS (
           SELECT event_groups.organization_id,
              efforts.person_id,
              count(*) AS finish_year_count
             FROM ((efforts
               JOIN events ON ((events.id = efforts.event_id)))
               JOIN event_groups ON ((event_groups.id = events.event_group_id)))
            WHERE (efforts.finished AND (EXTRACT(year FROM events.scheduled_start_time) < (2026)::numeric))
            GROUP BY event_groups.organization_id, efforts.person_id
          ), vmulti_year_count AS (
           SELECT historical_facts.organization_id,
              historical_facts.person_id,
              historical_facts.quantity AS vmulti_year_count
             FROM historical_facts
            WHERE (historical_facts.kind = 3)
          ), volunteer_year_count AS (
           SELECT historical_facts.organization_id,
              historical_facts.person_id,
              count(DISTINCT historical_facts.year) AS volunteer_year_count
             FROM historical_facts
            WHERE ((historical_facts.kind = ANY (ARRAY[1, 2])) AND (historical_facts.year < 2026))
            GROUP BY historical_facts.organization_id, historical_facts.person_id
          ), major_volunteer_year_count AS (
           SELECT historical_facts.organization_id,
              historical_facts.person_id,
              count(*) AS major_volunteer_year_count
             FROM historical_facts
            WHERE ((historical_facts.kind = 2) AND (historical_facts.year = 2025))
            GROUP BY historical_facts.organization_id, historical_facts.person_id
          ), all_counts AS (
           SELECT applicants.organization_id,
              applicants.person_id,
              applicants.external_id,
              applicants.finisher,
              applicants.gender,
              (
                  CASE
                      WHEN applicants.finisher THEN COALESCE(dns_since_last_start_count.dns_since_last_start_count, (0)::bigint)
                      ELSE COALESCE(dns_since_last_reset_count.dns_since_last_reset_count, (0)::bigint)
                  END)::integer AS dns_ticket_count,
              (COALESCE(finish_year_count.finish_year_count, (0)::bigint))::integer AS finish_ticket_count,
              (((COALESCE(volunteer_year_count.volunteer_year_count, (0)::bigint) + COALESCE(vmulti_year_count.vmulti_year_count, 0)) / 3))::integer AS volunteer_ticket_count,
              (COALESCE(major_volunteer_year_count.major_volunteer_year_count, (0)::bigint))::integer AS volunteer_major_ticket_count
             FROM ((((((applicants
               LEFT JOIN dns_since_last_start_count USING (organization_id, person_id))
               LEFT JOIN dns_since_last_reset_count USING (organization_id, person_id))
               LEFT JOIN finish_year_count USING (organization_id, person_id))
               LEFT JOIN vmulti_year_count USING (organization_id, person_id))
               LEFT JOIN volunteer_year_count USING (organization_id, person_id))
               LEFT JOIN major_volunteer_year_count USING (organization_id, person_id))
          )
   SELECT row_number() OVER () AS id,
      organization_id,
      person_id,
      external_id,
      gender,
      finisher,
          CASE
              WHEN ((gender = 0) AND finisher) THEN 'Male Finishers'::text
              WHEN (gender = 0) THEN 'Male Nevers'::text
              WHEN finisher THEN 'Female Finishers'::text
              ELSE 'Female Nevers'::text
          END AS division,
      dns_ticket_count,
      finish_ticket_count,
      volunteer_ticket_count,
      volunteer_major_ticket_count,
      (
          CASE
              WHEN finisher THEN (((((dns_ticket_count + finish_ticket_count) + volunteer_ticket_count) + volunteer_major_ticket_count) + 1))::double precision
              ELSE pow((2)::double precision, (((dns_ticket_count + volunteer_ticket_count) + volunteer_major_ticket_count))::double precision)
          END)::integer AS ticket_count
     FROM all_counts;
  SQL
  create_view "lotteries_calculations_hilo_2025s", sql_definition: <<-SQL
      WITH applicants AS (
           SELECT historical_facts.organization_id,
              historical_facts.person_id,
              historical_facts.external_id,
              historical_facts.gender
             FROM historical_facts
            WHERE ((historical_facts.kind = 11) AND (historical_facts.year = 2025))
          ), high_lonesome_course_ids AS (
           SELECT courses.id
             FROM courses
            WHERE ((courses.name)::text ~~* 'high lonesome 100'::text)
          ), last_legacy_reset_year AS (
           SELECT historical_facts.organization_id,
              historical_facts.person_id,
              max(historical_facts.year) AS last_legacy_reset_year
             FROM historical_facts
            WHERE ((historical_facts.kind = 16) AND (historical_facts.person_id IS NOT NULL))
            GROUP BY historical_facts.organization_id, historical_facts.person_id
          ), last_start_year AS (
           SELECT event_groups.organization_id,
              efforts.person_id,
              max(EXTRACT(year FROM events.scheduled_start_time)) AS last_start_year
             FROM ((efforts
               JOIN events ON ((events.id = efforts.event_id)))
               JOIN event_groups ON ((event_groups.id = events.event_group_id)))
            WHERE (efforts.started AND (events.course_id IN ( SELECT high_lonesome_course_ids.id
                     FROM high_lonesome_course_ids)))
            GROUP BY event_groups.organization_id, efforts.person_id
          ), last_reset_year AS (
           SELECT last_legacy_reset_year.organization_id,
              last_legacy_reset_year.person_id,
              GREATEST((last_legacy_reset_year.last_legacy_reset_year)::numeric, last_start_year.last_start_year) AS last_reset_year
             FROM (last_legacy_reset_year
               LEFT JOIN last_start_year USING (organization_id, person_id))
          ), applications_since_last_reset_count AS (
           SELECT historical_facts.organization_id,
              historical_facts.person_id,
              count(*) AS applications_since_last_reset_count
             FROM (historical_facts
               LEFT JOIN last_reset_year USING (organization_id, person_id))
            WHERE ((historical_facts.kind = 11) AND (historical_facts.year < 2025) AND ((historical_facts.year)::numeric > COALESCE(last_reset_year.last_reset_year, (0)::numeric)) AND (historical_facts.person_id IS NOT NULL))
            GROUP BY historical_facts.organization_id, historical_facts.person_id
          ), finish_year_count AS (
           SELECT event_groups.organization_id,
              efforts.person_id,
              count(*) AS finish_year_count
             FROM ((efforts
               JOIN events ON ((events.id = efforts.event_id)))
               JOIN event_groups ON ((event_groups.id = events.event_group_id)))
            WHERE (efforts.finished AND (events.course_id IN ( SELECT high_lonesome_course_ids.id
                     FROM high_lonesome_course_ids)) AND (EXTRACT(year FROM events.scheduled_start_time) < (2025)::numeric))
            GROUP BY event_groups.organization_id, efforts.person_id
          ), volunteer_point_count AS (
           SELECT historical_facts.organization_id,
              historical_facts.person_id,
              LEAST(sum(historical_facts.quantity), (30)::bigint) AS volunteer_point_count
             FROM historical_facts
            WHERE ((historical_facts.kind = 17) AND (historical_facts.year <= 2025))
            GROUP BY historical_facts.organization_id, historical_facts.person_id
          ), trail_work_hour_count AS (
           SELECT historical_facts.organization_id,
              historical_facts.person_id,
              LEAST(sum(historical_facts.quantity), (80)::bigint) AS trail_work_hour_count
             FROM historical_facts
            WHERE ((historical_facts.kind = 18) AND (historical_facts.year <= 2025))
            GROUP BY historical_facts.organization_id, historical_facts.person_id
          ), all_counts AS (
           SELECT applicants.organization_id,
              applicants.person_id,
              applicants.external_id,
              applicants.gender,
              last_reset_year.last_reset_year,
              (COALESCE(applications_since_last_reset_count.applications_since_last_reset_count, (0)::bigint))::integer AS application_count,
                  CASE
                      WHEN (finish_year_count.finish_year_count IS NULL) THEN (0)::numeric
                      WHEN (finish_year_count.finish_year_count = 0) THEN (0)::numeric
                      WHEN (finish_year_count.finish_year_count = 1) THEN 0.5
                      WHEN (finish_year_count.finish_year_count = 2) THEN (1)::numeric
                      WHEN (finish_year_count.finish_year_count = 3) THEN 1.5
                      ELSE 0.5
                  END AS weighted_finish_count,
              COALESCE(volunteer_point_count.volunteer_point_count, (0)::bigint) AS volunteer_points,
              (COALESCE(trail_work_hour_count.trail_work_hour_count, (0)::bigint) / 8) AS trail_work_shifts
             FROM (((((applicants
               LEFT JOIN last_reset_year USING (organization_id, person_id))
               LEFT JOIN applications_since_last_reset_count USING (organization_id, person_id))
               LEFT JOIN finish_year_count USING (organization_id, person_id))
               LEFT JOIN volunteer_point_count USING (organization_id, person_id))
               LEFT JOIN trail_work_hour_count USING (organization_id, person_id))
          )
   SELECT row_number() OVER () AS id,
      organization_id,
      person_id,
      external_id,
      gender,
          CASE
              WHEN (gender = 0) THEN 'Male'::text
              ELSE 'Female'::text
          END AS division,
      last_reset_year,
      application_count,
      weighted_finish_count,
      volunteer_points,
      trail_work_shifts,
      (((pow((2)::numeric, (((application_count)::numeric + weighted_finish_count) + (1)::numeric)))::double precision + ((2)::double precision * ln((((volunteer_points + trail_work_shifts) + 1))::double precision))))::integer AS ticket_count
     FROM all_counts;
  SQL
  create_view "lotteries_calculations_single_ticket_2025s", sql_definition: <<-SQL
      WITH applicants AS (
           SELECT historical_facts.organization_id,
              historical_facts.person_id,
              any_value(historical_facts.external_id) AS external_id,
              any_value(historical_facts.gender) AS gender
             FROM historical_facts
            WHERE ((historical_facts.kind = 11) AND (historical_facts.year = 2024))
            GROUP BY historical_facts.organization_id, historical_facts.person_id
          )
   SELECT row_number() OVER () AS id,
      organization_id,
      person_id,
      external_id,
      gender,
          CASE
              WHEN (gender = 0) THEN 'Male'::text
              ELSE 'Female'::text
          END AS division,
      1 AS ticket_count
     FROM applicants;
  SQL
  create_view "lotteries_division_rankings", sql_definition: <<-SQL
      WITH ranked_draws AS (
           SELECT lottery_tickets.lottery_entrant_id,
              rank() OVER division_window AS division_rank
             FROM ((lottery_tickets
               JOIN lottery_draws ON ((lottery_draws.lottery_ticket_id = lottery_tickets.id)))
               JOIN lottery_entrants lottery_entrants_1 ON ((lottery_entrants_1.id = lottery_tickets.lottery_entrant_id)))
            WINDOW division_window AS (PARTITION BY lottery_entrants_1.lottery_division_id ORDER BY
                  CASE
                      WHEN ((lottery_entrants_1.withdrawn IS FALSE) OR (lottery_entrants_1.withdrawn IS NULL)) THEN 0
                      WHEN (lottery_entrants_1.withdrawn IS TRUE) THEN 1
                      ELSE NULL::integer
                  END, lottery_draws.created_at)
          )
   SELECT lottery_entrants.id AS lottery_entrant_id,
      lottery_divisions.name AS division_name,
      ranked_draws.division_rank,
          CASE
              WHEN lottery_entrants.withdrawn THEN 4
              WHEN (ranked_draws.division_rank <= lottery_divisions.maximum_entries) THEN 0
              WHEN (ranked_draws.division_rank <= (lottery_divisions.maximum_entries + lottery_divisions.maximum_wait_list)) THEN 1
              WHEN (ranked_draws.division_rank IS NOT NULL) THEN 2
              ELSE 3
          END AS draw_status
     FROM ((lottery_entrants
       LEFT JOIN ranked_draws ON ((ranked_draws.lottery_entrant_id = lottery_entrants.id)))
       JOIN lottery_divisions ON ((lottery_entrants.lottery_division_id = lottery_divisions.id)));
  SQL
  create_view "lottery_division_ticket_stats", sql_definition: <<-SQL
      WITH entrant_list AS (
           SELECT DISTINCT ON (lottery_entrants.id) lottery_divisions.name AS division_name,
              lottery_entrants.lottery_division_id AS division_id,
              lottery_tickets.lottery_id,
              lottery_entrants.first_name,
              lottery_entrants.last_name,
              lottery_entrants.number_of_tickets,
              ((lottery_draws.id IS NOT NULL) AND (lottery_draws."position" <= lottery_divisions.maximum_entries)) AS accepted,
              ((lottery_draws.id IS NOT NULL) AND (lottery_draws."position" > lottery_divisions.maximum_entries)) AS waitlisted
             FROM (((lottery_entrants
               JOIN lottery_divisions ON ((lottery_divisions.id = lottery_entrants.lottery_division_id)))
               JOIN lottery_tickets ON ((lottery_tickets.lottery_entrant_id = lottery_entrants.id)))
               LEFT JOIN lottery_draws ON ((lottery_draws.lottery_ticket_id = lottery_tickets.id)))
            ORDER BY lottery_entrants.id, lottery_draws.id
          )
   SELECT lottery_id,
      division_id,
      division_name,
      number_of_tickets,
      count(*) FILTER (WHERE accepted) AS accepted_entrants_count,
      count(*) FILTER (WHERE waitlisted) AS waitlisted_entrants_count,
      count(*) AS entrants_count
     FROM entrant_list
    GROUP BY lottery_id, division_id, division_name, number_of_tickets
    ORDER BY lottery_id, division_id, division_name, number_of_tickets;
  SQL
end
