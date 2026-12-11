class AddHistoryFindingsAndAuditing < ActiveRecord::Migration[8.1]
  def change
    add_column :snapshots, :duplicate_of_id, :bigint
    add_index :snapshots, [ :project_id, :id ], unique: true
    add_foreign_key :snapshots, :snapshots, column: [ :project_id, :duplicate_of_id ],
      primary_key: [ :project_id, :id ], on_delete: :cascade

    create_table :snapshot_requests do |t|
      t.uuid :request_key, null: false
      t.references :snapshot, null: false, foreign_key: { on_delete: :cascade }
      t.timestamps
      t.index :request_key, unique: true
    end

    create_table :scan_imports do |t|
      t.references :snapshot, null: false, foreign_key: { on_delete: :cascade }
      t.references :imported_by, null: false, foreign_key: { to_table: :users }
      t.string :provider
      t.string :status, default: "queued", null: false
      t.string :filename, null: false
      t.string :fingerprint, limit: 64, null: false
      t.string :storage_key, null: false
      t.string :error_code
      t.timestamps
      t.index [ :snapshot_id, :created_at ]
      t.index [ :snapshot_id, :id ], unique: true
      t.check_constraint "status IN ('queued','importing','completed','failed')", name: "scan_imports_status_allowed"
    end

    create_table :findings do |t|
      t.references :snapshot, null: false, foreign_key: { on_delete: :cascade }
      t.bigint :scan_import_id, null: false
      t.bigint :source_file_id
      t.bigint :code_node_id
      t.string :provider, null: false
      t.text :rule_id, null: false
      t.string :fingerprint, limit: 64, null: false
      t.string :severity, null: false
      t.string :original_severity
      t.text :message, null: false
      t.text :path
      t.integer :line
      t.timestamps
      t.index [ :scan_import_id, :fingerprint ], unique: true
      t.index [ :snapshot_id, :severity ]
      t.index [ :snapshot_id, :source_file_id ]
      t.index [ :snapshot_id, :code_node_id ]
      t.check_constraint "severity IN ('critical','high','medium','low','info','unknown')", name: "findings_severity_allowed"
    end
    { scan_import_id: :scan_imports, source_file_id: :source_files, code_node_id: :code_nodes }.each do |column, table|
      add_foreign_key :findings, table, column: [ :snapshot_id, column ], primary_key: [ :snapshot_id, :id ], on_delete: :cascade
    end

    create_table :audit_events do |t|
      t.references :actor, foreign_key: { to_table: :users, on_delete: :nullify }
      t.string :action, null: false
      t.string :target_type, null: false
      t.bigint :target_id, null: false
      t.jsonb :payload, null: false, default: {}
      t.timestamps
      t.index [ :actor_id, :created_at ]
      t.index :created_at
    end

    create_table :workspace_settings do |t|
      t.integer :retention_days, null: false, default: 30
      t.timestamps
      t.check_constraint "id = 1 AND retention_days BETWEEN 1 AND 365", name: "workspace_retention_valid"
    end
  end
end
