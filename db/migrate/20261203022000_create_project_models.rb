class CreateProjectModels < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :role, :string, default: "viewer", null: false
    add_check_constraint :users, "role IN ('admin', 'viewer')", name: "users_role_allowed"

    create_table :mounted_sources do |t|
      t.string :name, null: false, limit: 120
      t.string :relative_path, null: false, limit: 1024
      t.timestamps
      t.index :relative_path, unique: true
    end

    create_table :projects do |t|
      t.string :name, null: false, limit: 120
      t.string :slug, null: false, limit: 80
      t.string :source_kind, null: false
      t.string :source_locator, null: false
      t.jsonb :language_overrides, null: false, default: {}
      t.references :created_by, null: false, foreign_key: { to_table: :users }
      t.timestamps
      t.index :slug, unique: true
      t.check_constraint "source_kind IN ('archive', 'mounted')", name: "projects_source_kind_allowed"
    end

    create_table :snapshots do |t|
      t.references :project, null: false, foreign_key: true
      t.string :status, default: "queued", null: false
      t.uuid :request_key, null: false
      t.string :source_digest, limit: 64
      t.string :revision, limit: 64
      t.string :analyzer_version
      t.jsonb :stats, null: false, default: {}
      t.integer :progress, null: false, default: 0
      t.string :error_code
      t.boolean :force, null: false, default: false
      t.datetime :started_at
      t.datetime :finished_at
      t.timestamps
      t.index :request_key, unique: true
      t.index [ :project_id, :created_at ]
      t.index [ :project_id, :source_digest, :analyzer_version ]
      t.check_constraint "status IN ('queued','preparing','analyzing','importing','completed','partial','failed')",
        name: "snapshots_status_allowed"
      t.check_constraint "progress BETWEEN 0 AND 100", name: "snapshots_progress_range"
    end
  end
end
