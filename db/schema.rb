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

ActiveRecord::Schema[8.1].define(version: 2026_12_04_010000) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "pg_catalog.plpgsql"

  create_table "audit_events", force: :cascade do |t|
    t.bigint "actor_id"
    t.string "action", null: false
    t.string "target_type", null: false
    t.bigint "target_id", null: false
    t.jsonb "payload", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["actor_id", "created_at"], name: "index_audit_events_on_actor_id_and_created_at"
    t.index ["actor_id"], name: "index_audit_events_on_actor_id"
    t.index ["created_at"], name: "index_audit_events_on_created_at"
  end

  create_table "code_edges", force: :cascade do |t|
    t.bigint "snapshot_id", null: false
    t.bigint "from_node_id", null: false
    t.bigint "to_node_id", null: false
    t.string "kind", null: false
    t.string "confidence", default: "exact", null: false
    t.jsonb "details", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["snapshot_id", "from_node_id", "to_node_id", "kind"], name: "code_edges_identity", unique: true
    t.index ["snapshot_id", "to_node_id"], name: "index_code_edges_on_snapshot_id_and_to_node_id"
    t.index ["snapshot_id"], name: "index_code_edges_on_snapshot_id"
    t.check_constraint "(kind::text = ANY (ARRAY['contains'::character varying::text, 'imports'::character varying::text, 'inherits'::character varying::text])) AND confidence::text = 'exact'::text", name: "code_edges_exact_kinds"
  end

  create_table "code_nodes", force: :cascade do |t|
    t.bigint "snapshot_id", null: false
    t.bigint "source_file_id"
    t.string "stable_key", limit: 64, null: false
    t.string "kind", null: false
    t.string "language"
    t.text "name", null: false
    t.text "qualified_name", null: false
    t.integer "start_line"
    t.integer "end_line"
    t.jsonb "metrics", default: {}, null: false
    t.string "content_sha256", limit: 64
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["snapshot_id", "id"], name: "index_code_nodes_on_snapshot_id_and_id", unique: true
    t.index ["snapshot_id", "kind", "language"], name: "index_code_nodes_on_snapshot_id_and_kind_and_language"
    t.index ["snapshot_id", "source_file_id"], name: "index_code_nodes_on_snapshot_id_and_source_file_id"
    t.index ["snapshot_id", "stable_key"], name: "index_code_nodes_on_snapshot_id_and_stable_key", unique: true
    t.index ["snapshot_id"], name: "index_code_nodes_on_snapshot_id"
    t.check_constraint "kind::text = ANY (ARRAY['directory'::character varying::text, 'file'::character varying::text, 'class'::character varying::text, 'module'::character varying::text, 'namespace'::character varying::text, 'interface'::character varying::text, 'enum'::character varying::text, 'struct'::character varying::text, 'type'::character varying::text, 'function'::character varying::text, 'method'::character varying::text])", name: "code_nodes_kind_allowed"
    t.check_constraint "language::text = ANY (ARRAY['ruby'::character varying, 'java'::character varying, 'c'::character varying, 'cpp'::character varying, 'csharp'::character varying, 'python'::character varying, 'javascript'::character varying, 'typescript'::character varying, 'rust'::character varying]::text[])", name: "code_nodes_language_allowed"
  end

  create_table "findings", force: :cascade do |t|
    t.bigint "snapshot_id", null: false
    t.bigint "scan_import_id", null: false
    t.bigint "source_file_id"
    t.bigint "code_node_id"
    t.string "provider", null: false
    t.text "rule_id", null: false
    t.string "fingerprint", limit: 64, null: false
    t.string "severity", null: false
    t.string "original_severity"
    t.text "message", null: false
    t.text "path"
    t.integer "line"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["scan_import_id", "fingerprint"], name: "index_findings_on_scan_import_id_and_fingerprint", unique: true
    t.index ["snapshot_id", "code_node_id"], name: "index_findings_on_snapshot_id_and_code_node_id"
    t.index ["snapshot_id", "severity"], name: "index_findings_on_snapshot_id_and_severity"
    t.index ["snapshot_id", "source_file_id"], name: "index_findings_on_snapshot_id_and_source_file_id"
    t.index ["snapshot_id"], name: "index_findings_on_snapshot_id"
    t.check_constraint "severity::text = ANY (ARRAY['critical'::character varying, 'high'::character varying, 'medium'::character varying, 'low'::character varying, 'info'::character varying, 'unknown'::character varying]::text[])", name: "findings_severity_allowed"
  end

  create_table "mounted_sources", force: :cascade do |t|
    t.string "name", limit: 120, null: false
    t.string "relative_path", limit: 1024, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["relative_path"], name: "index_mounted_sources_on_relative_path", unique: true
  end

  create_table "parse_diagnostics", force: :cascade do |t|
    t.bigint "snapshot_id", null: false
    t.bigint "source_file_id"
    t.text "path"
    t.string "code", null: false
    t.string "level", null: false
    t.text "message", null: false
    t.integer "line"
    t.integer "byte_column"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["snapshot_id", "level"], name: "index_parse_diagnostics_on_snapshot_id_and_level"
    t.index ["snapshot_id"], name: "index_parse_diagnostics_on_snapshot_id"
  end

  create_table "projects", force: :cascade do |t|
    t.string "name", limit: 120, null: false
    t.string "slug", limit: 80, null: false
    t.string "source_kind", null: false
    t.string "source_locator", null: false
    t.jsonb "language_overrides", default: {}, null: false
    t.bigint "created_by_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["created_by_id"], name: "index_projects_on_created_by_id"
    t.index ["slug"], name: "index_projects_on_slug", unique: true
    t.check_constraint "source_kind::text = ANY (ARRAY['archive'::character varying::text, 'mounted'::character varying::text])", name: "projects_source_kind_allowed"
  end

  create_table "scan_imports", force: :cascade do |t|
    t.bigint "snapshot_id", null: false
    t.bigint "imported_by_id", null: false
    t.string "provider"
    t.string "status", default: "queued", null: false
    t.string "filename", null: false
    t.string "fingerprint", limit: 64, null: false
    t.string "storage_key", null: false
    t.string "error_code"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["imported_by_id"], name: "index_scan_imports_on_imported_by_id"
    t.index ["snapshot_id", "created_at"], name: "index_scan_imports_on_snapshot_id_and_created_at"
    t.index ["snapshot_id", "id"], name: "index_scan_imports_on_snapshot_id_and_id", unique: true
    t.index ["snapshot_id"], name: "index_scan_imports_on_snapshot_id"
    t.check_constraint "status::text = ANY (ARRAY['queued'::character varying, 'importing'::character varying, 'completed'::character varying, 'failed'::character varying]::text[])", name: "scan_imports_status_allowed"
  end

  create_table "sessions", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.string "ip_address"
    t.string "user_agent"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["user_id"], name: "index_sessions_on_user_id"
  end

  create_table "snapshot_requests", force: :cascade do |t|
    t.uuid "request_key", null: false
    t.bigint "snapshot_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["request_key"], name: "index_snapshot_requests_on_request_key", unique: true
    t.index ["snapshot_id"], name: "index_snapshot_requests_on_snapshot_id"
  end

  create_table "snapshots", force: :cascade do |t|
    t.bigint "project_id", null: false
    t.string "status", default: "queued", null: false
    t.uuid "request_key", null: false
    t.string "source_digest", limit: 64
    t.string "revision", limit: 64
    t.string "analyzer_version"
    t.jsonb "stats", default: {}, null: false
    t.integer "progress", default: 0, null: false
    t.string "error_code"
    t.boolean "force", default: false, null: false
    t.datetime "started_at"
    t.datetime "finished_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "duplicate_of_id"
    t.index ["project_id", "created_at"], name: "index_snapshots_on_project_id_and_created_at"
    t.index ["project_id", "id"], name: "index_snapshots_on_project_id_and_id", unique: true
    t.index ["project_id", "source_digest", "analyzer_version"], name: "idx_on_project_id_source_digest_analyzer_version_9d884b4464"
    t.index ["project_id"], name: "index_snapshots_on_project_id"
    t.index ["request_key"], name: "index_snapshots_on_request_key", unique: true
    t.check_constraint "progress >= 0 AND progress <= 100", name: "snapshots_progress_range"
    t.check_constraint "status::text = ANY (ARRAY['queued'::character varying::text, 'preparing'::character varying::text, 'analyzing'::character varying::text, 'importing'::character varying::text, 'completed'::character varying::text, 'partial'::character varying::text, 'failed'::character varying::text])", name: "snapshots_status_allowed"
  end

  create_table "solid_queue_batch_executions", force: :cascade do |t|
    t.bigint "job_id", null: false
    t.bigint "batch_id", null: false
    t.datetime "created_at", null: false
    t.index ["batch_id"], name: "index_solid_queue_batch_executions_on_batch_id"
    t.index ["job_id"], name: "index_solid_queue_batch_executions_on_job_id", unique: true
  end

  create_table "solid_queue_batches", force: :cascade do |t|
    t.string "active_job_batch_id"
    t.string "description"
    t.text "on_finish"
    t.text "on_success"
    t.text "on_failure"
    t.text "metadata"
    t.integer "total_jobs", default: 0, null: false
    t.integer "completed_jobs", default: 0, null: false
    t.integer "failed_jobs", default: 0, null: false
    t.datetime "enqueued_at"
    t.datetime "finished_at"
    t.datetime "failed_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["active_job_batch_id"], name: "index_solid_queue_batches_on_active_job_batch_id", unique: true
    t.index ["finished_at"], name: "index_solid_queue_batches_on_finished_at"
  end

  create_table "solid_queue_blocked_executions", force: :cascade do |t|
    t.bigint "job_id", null: false
    t.string "queue_name", null: false
    t.integer "priority", default: 0, null: false
    t.string "concurrency_key", null: false
    t.datetime "expires_at", null: false
    t.datetime "created_at", null: false
    t.index ["concurrency_key", "priority", "job_id"], name: "index_solid_queue_blocked_executions_for_release"
    t.index ["expires_at", "concurrency_key"], name: "index_solid_queue_blocked_executions_for_maintenance"
    t.index ["job_id"], name: "index_solid_queue_blocked_executions_on_job_id", unique: true
  end

  create_table "solid_queue_claimed_executions", force: :cascade do |t|
    t.bigint "job_id", null: false
    t.bigint "process_id"
    t.datetime "created_at", null: false
    t.index ["job_id"], name: "index_solid_queue_claimed_executions_on_job_id", unique: true
    t.index ["process_id", "job_id"], name: "index_solid_queue_claimed_executions_on_process_id_and_job_id"
  end

  create_table "solid_queue_failed_executions", force: :cascade do |t|
    t.bigint "job_id", null: false
    t.text "error"
    t.datetime "created_at", null: false
    t.index ["job_id"], name: "index_solid_queue_failed_executions_on_job_id", unique: true
  end

  create_table "solid_queue_jobs", force: :cascade do |t|
    t.string "queue_name", null: false
    t.string "class_name", null: false
    t.text "arguments"
    t.integer "priority", default: 0, null: false
    t.string "active_job_id"
    t.datetime "scheduled_at"
    t.datetime "finished_at"
    t.string "concurrency_key"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "batch_id"
    t.index ["active_job_id"], name: "index_solid_queue_jobs_on_active_job_id"
    t.index ["batch_id"], name: "index_solid_queue_jobs_on_batch_id"
    t.index ["class_name"], name: "index_solid_queue_jobs_on_class_name"
    t.index ["finished_at"], name: "index_solid_queue_jobs_on_finished_at"
    t.index ["queue_name", "finished_at"], name: "index_solid_queue_jobs_for_filtering"
    t.index ["scheduled_at", "finished_at"], name: "index_solid_queue_jobs_for_alerting"
  end

  create_table "solid_queue_pauses", force: :cascade do |t|
    t.string "queue_name", null: false
    t.datetime "created_at", null: false
    t.index ["queue_name"], name: "index_solid_queue_pauses_on_queue_name", unique: true
  end

  create_table "solid_queue_processes", force: :cascade do |t|
    t.string "kind", null: false
    t.datetime "last_heartbeat_at", null: false
    t.bigint "supervisor_id"
    t.integer "pid", null: false
    t.string "hostname"
    t.text "metadata"
    t.datetime "created_at", null: false
    t.string "name", null: false
    t.index ["last_heartbeat_at"], name: "index_solid_queue_processes_on_last_heartbeat_at"
    t.index ["name", "supervisor_id"], name: "index_solid_queue_processes_on_name_and_supervisor_id", unique: true
    t.index ["supervisor_id"], name: "index_solid_queue_processes_on_supervisor_id"
  end

  create_table "solid_queue_ready_executions", force: :cascade do |t|
    t.bigint "job_id", null: false
    t.string "queue_name", null: false
    t.integer "priority", default: 0, null: false
    t.datetime "created_at", null: false
    t.index ["job_id"], name: "index_solid_queue_ready_executions_on_job_id", unique: true
    t.index ["priority", "job_id"], name: "index_solid_queue_poll_all"
    t.index ["queue_name", "priority", "job_id"], name: "index_solid_queue_poll_by_queue"
  end

  create_table "solid_queue_recurring_executions", force: :cascade do |t|
    t.bigint "job_id", null: false
    t.string "task_key", null: false
    t.datetime "run_at", null: false
    t.datetime "created_at", null: false
    t.index ["job_id"], name: "index_solid_queue_recurring_executions_on_job_id", unique: true
    t.index ["task_key", "run_at"], name: "index_solid_queue_recurring_executions_on_task_key_and_run_at", unique: true
  end

  create_table "solid_queue_recurring_tasks", force: :cascade do |t|
    t.string "key", null: false
    t.string "schedule", null: false
    t.string "command", limit: 2048
    t.string "class_name"
    t.text "arguments"
    t.string "queue_name"
    t.integer "priority", default: 0
    t.boolean "static", default: true, null: false
    t.text "description"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["key"], name: "index_solid_queue_recurring_tasks_on_key", unique: true
    t.index ["static"], name: "index_solid_queue_recurring_tasks_on_static"
  end

  create_table "solid_queue_scheduled_executions", force: :cascade do |t|
    t.bigint "job_id", null: false
    t.string "queue_name", null: false
    t.integer "priority", default: 0, null: false
    t.datetime "scheduled_at", null: false
    t.datetime "created_at", null: false
    t.index ["job_id"], name: "index_solid_queue_scheduled_executions_on_job_id", unique: true
    t.index ["scheduled_at", "priority", "job_id"], name: "index_solid_queue_dispatch_all"
  end

  create_table "solid_queue_semaphores", force: :cascade do |t|
    t.string "key", null: false
    t.integer "value", default: 1, null: false
    t.datetime "expires_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["expires_at"], name: "index_solid_queue_semaphores_on_expires_at"
    t.index ["key", "value"], name: "index_solid_queue_semaphores_on_key_and_value"
    t.index ["key"], name: "index_solid_queue_semaphores_on_key", unique: true
  end

  create_table "source_files", force: :cascade do |t|
    t.bigint "snapshot_id", null: false
    t.text "path", null: false
    t.string "language", null: false
    t.string "sha256", limit: 64, null: false
    t.bigint "bytes", null: false
    t.integer "line_count", null: false
    t.integer "loc", null: false
    t.string "parse_status", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["language"], name: "index_source_files_on_language"
    t.index ["snapshot_id", "id"], name: "index_source_files_on_snapshot_id_and_id", unique: true
    t.index ["snapshot_id", "path"], name: "index_source_files_on_snapshot_id_and_path", unique: true
    t.index ["snapshot_id"], name: "index_source_files_on_snapshot_id"
    t.check_constraint "language::text = ANY (ARRAY['ruby'::character varying, 'java'::character varying, 'c'::character varying, 'cpp'::character varying, 'csharp'::character varying, 'python'::character varying, 'javascript'::character varying, 'typescript'::character varying, 'rust'::character varying]::text[])", name: "source_files_language_allowed"
    t.check_constraint "parse_status::text = ANY (ARRAY['parsed'::character varying::text, 'parse_error'::character varying::text])", name: "source_files_status_allowed"
  end

  create_table "unresolved_references", force: :cascade do |t|
    t.bigint "snapshot_id", null: false
    t.bigint "source_node_id", null: false
    t.text "raw_target", null: false
    t.string "kind", null: false
    t.integer "line", null: false
    t.string "reason", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["snapshot_id", "kind"], name: "index_unresolved_references_on_snapshot_id_and_kind"
    t.index ["snapshot_id", "source_node_id"], name: "index_unresolved_references_on_snapshot_id_and_source_node_id"
    t.index ["snapshot_id"], name: "index_unresolved_references_on_snapshot_id"
  end

  create_table "users", force: :cascade do |t|
    t.string "email_address", null: false
    t.string "password_digest", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "role", default: "viewer", null: false
    t.index ["email_address"], name: "index_users_on_email_address", unique: true
    t.check_constraint "role::text = ANY (ARRAY['admin'::character varying::text, 'viewer'::character varying::text])", name: "users_role_allowed"
  end

  create_table "workspace_settings", force: :cascade do |t|
    t.integer "retention_days", default: 30, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.check_constraint "id = 1 AND retention_days >= 1 AND retention_days <= 365", name: "workspace_retention_valid"
  end

  add_foreign_key "audit_events", "users", column: "actor_id", on_delete: :nullify
  add_foreign_key "code_edges", "code_nodes", column: ["snapshot_id", "from_node_id"], primary_key: ["snapshot_id", "id"], on_delete: :cascade
  add_foreign_key "code_edges", "code_nodes", column: ["snapshot_id", "to_node_id"], primary_key: ["snapshot_id", "id"], on_delete: :cascade
  add_foreign_key "code_edges", "snapshots", on_delete: :cascade
  add_foreign_key "code_nodes", "snapshots", on_delete: :cascade
  add_foreign_key "code_nodes", "source_files", column: ["snapshot_id", "source_file_id"], primary_key: ["snapshot_id", "id"], on_delete: :cascade
  add_foreign_key "findings", "code_nodes", column: ["snapshot_id", "code_node_id"], primary_key: ["snapshot_id", "id"], on_delete: :cascade
  add_foreign_key "findings", "scan_imports", column: ["snapshot_id", "scan_import_id"], primary_key: ["snapshot_id", "id"], on_delete: :cascade
  add_foreign_key "findings", "snapshots", on_delete: :cascade
  add_foreign_key "findings", "source_files", column: ["snapshot_id", "source_file_id"], primary_key: ["snapshot_id", "id"], on_delete: :cascade
  add_foreign_key "parse_diagnostics", "snapshots", on_delete: :cascade
  add_foreign_key "parse_diagnostics", "source_files", column: ["snapshot_id", "source_file_id"], primary_key: ["snapshot_id", "id"], on_delete: :cascade
  add_foreign_key "projects", "users", column: "created_by_id"
  add_foreign_key "scan_imports", "snapshots", on_delete: :cascade
  add_foreign_key "scan_imports", "users", column: "imported_by_id"
  add_foreign_key "sessions", "users"
  add_foreign_key "snapshot_requests", "snapshots", on_delete: :cascade
  add_foreign_key "snapshots", "projects"
  add_foreign_key "snapshots", "snapshots", column: ["project_id", "duplicate_of_id"], primary_key: ["project_id", "id"], on_delete: :cascade
  add_foreign_key "solid_queue_batch_executions", "solid_queue_batches", column: "batch_id", on_delete: :cascade
  add_foreign_key "solid_queue_batch_executions", "solid_queue_jobs", column: "job_id", on_delete: :cascade
  add_foreign_key "solid_queue_blocked_executions", "solid_queue_jobs", column: "job_id", on_delete: :cascade
  add_foreign_key "solid_queue_claimed_executions", "solid_queue_jobs", column: "job_id", on_delete: :cascade
  add_foreign_key "solid_queue_failed_executions", "solid_queue_jobs", column: "job_id", on_delete: :cascade
  add_foreign_key "solid_queue_ready_executions", "solid_queue_jobs", column: "job_id", on_delete: :cascade
  add_foreign_key "solid_queue_recurring_executions", "solid_queue_jobs", column: "job_id", on_delete: :cascade
  add_foreign_key "solid_queue_scheduled_executions", "solid_queue_jobs", column: "job_id", on_delete: :cascade
  add_foreign_key "source_files", "snapshots", on_delete: :cascade
  add_foreign_key "unresolved_references", "code_nodes", column: ["snapshot_id", "source_node_id"], primary_key: ["snapshot_id", "id"], on_delete: :cascade
  add_foreign_key "unresolved_references", "snapshots", on_delete: :cascade
end
