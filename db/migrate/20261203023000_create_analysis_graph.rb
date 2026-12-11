class CreateAnalysisGraph < ActiveRecord::Migration[8.1]
  LANGUAGES = "'ruby','java','c','cpp','csharp','python','javascript','typescript'"
  KINDS = "'directory','file','class','module','namespace','interface','enum','struct','type','function','method'"

  def change
    create_table :source_files do |t|
      t.references :snapshot, null: false, foreign_key: { on_delete: :cascade }
      t.text :path, null: false
      t.string :language, null: false
      t.string :sha256, limit: 64, null: false
      t.bigint :bytes, null: false
      t.integer :line_count, null: false
      t.integer :loc, null: false
      t.string :parse_status, null: false
      t.timestamps
      t.index [ :snapshot_id, :path ], unique: true
      t.index [ :snapshot_id, :id ], unique: true
      t.index :language
      t.check_constraint "language IN (#{LANGUAGES})", name: "source_files_language_allowed"
      t.check_constraint "parse_status IN ('parsed','parse_error')", name: "source_files_status_allowed"
    end

    create_table :code_nodes do |t|
      t.references :snapshot, null: false, foreign_key: { on_delete: :cascade }
      t.bigint :source_file_id
      t.string :stable_key, null: false, limit: 64
      t.string :kind, null: false
      t.string :language
      t.text :name, null: false
      t.text :qualified_name, null: false
      t.integer :start_line
      t.integer :end_line
      t.jsonb :metrics, null: false, default: {}
      t.string :content_sha256, limit: 64
      t.timestamps
      t.index [ :snapshot_id, :stable_key ], unique: true
      t.index [ :snapshot_id, :id ], unique: true
      t.index [ :snapshot_id, :kind, :language ]
      t.index [ :snapshot_id, :source_file_id ]
      t.check_constraint "kind IN (#{KINDS})", name: "code_nodes_kind_allowed"
      t.check_constraint "language IN (#{LANGUAGES})", name: "code_nodes_language_allowed"
    end
    add_foreign_key :code_nodes, :source_files, column: [ :snapshot_id, :source_file_id ],
      primary_key: [ :snapshot_id, :id ], on_delete: :cascade

    create_table :code_edges do |t|
      t.references :snapshot, null: false, foreign_key: { on_delete: :cascade }
      t.bigint :from_node_id, null: false
      t.bigint :to_node_id, null: false
      t.string :kind, null: false
      t.string :confidence, null: false, default: "exact"
      t.jsonb :details, null: false, default: {}
      t.timestamps
      t.index [ :snapshot_id, :from_node_id, :to_node_id, :kind ], unique: true, name: "code_edges_identity"
      t.index [ :snapshot_id, :to_node_id ]
      t.check_constraint "kind IN ('contains','imports','inherits') AND confidence = 'exact'",
        name: "code_edges_exact_kinds"
    end
    %i[from_node_id to_node_id].each do |column|
      add_foreign_key :code_edges, :code_nodes, column: [ :snapshot_id, column ],
        primary_key: [ :snapshot_id, :id ], on_delete: :cascade
    end

    create_table :unresolved_references do |t|
      t.references :snapshot, null: false, foreign_key: { on_delete: :cascade }
      t.bigint :source_node_id, null: false
      t.text :raw_target, null: false
      t.string :kind, null: false
      t.integer :line, null: false
      t.string :reason, null: false
      t.timestamps
      t.index [ :snapshot_id, :kind ]
      t.index [ :snapshot_id, :source_node_id ]
    end
    add_foreign_key :unresolved_references, :code_nodes, column: [ :snapshot_id, :source_node_id ],
      primary_key: [ :snapshot_id, :id ], on_delete: :cascade

    create_table :parse_diagnostics do |t|
      t.references :snapshot, null: false, foreign_key: { on_delete: :cascade }
      t.bigint :source_file_id
      t.text :path
      t.string :code, null: false
      t.string :level, null: false
      t.text :message, null: false
      t.integer :line
      t.integer :byte_column
      t.timestamps
      t.index [ :snapshot_id, :level ]
    end
    add_foreign_key :parse_diagnostics, :source_files, column: [ :snapshot_id, :source_file_id ],
      primary_key: [ :snapshot_id, :id ], on_delete: :cascade
  end
end
