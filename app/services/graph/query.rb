module Graph
  class Query
    DEFAULT_LIMIT = 1_000
    LEVELS = %w[file directory symbol].freeze
    GROUPED_KINDS = %w[directory file class interface module namespace enum struct type].freeze

    def initialize(snapshot, options)
      @snapshot = snapshot
      @level = options[:level].presence || "file"
      @languages = split(options[:languages], SourceFile::LANGUAGES)
      @kinds = split(options[:node_kinds], CodeNode::KINDS)
      @edge_kinds = split(options[:edge_kinds], CodeEdge::KINDS)
      @mode = options[:mode]
      @severity = options[:severity].to_s
      @from_snapshot_id = options[:from]
      @limit = (options[:limit].presence || DEFAULT_LIMIT).to_i.clamp(1, SourceImport::Limits.graph_nodes)
      unless @level.in?(LEVELS)
        raise ApplicationError.new("INVALID_GRAPH_LEVEL", "表示階層が無効です。")
      end

      @focus = @snapshot.code_nodes.find_by(id: options[:focus].to_s.delete_prefix("n")) if options[:focus].present?
    end

    def json
      @snapshot.ensure_ready!
      return call.to_json unless @mode.nil? || @mode == "structure"

      key = [ "graph/v1", @snapshot.cache_key_with_version, @level, @focus&.id,
        @languages&.sort, @kinds&.sort, @edge_kinds&.sort, @limit ]
      Rails.cache.fetch(key, expires_in: 10.minutes, race_condition_ttl: 3.seconds) { call.to_json }
    end

    def call
      @snapshot.ensure_ready!
      scope = node_scope
      total_nodes = scope.count
      truncated = total_nodes > @limit
      if truncated && @level != "file"
        @level = "file"
        scope = node_scope
      end
      nodes = scope.order(:stable_key).limit(@limit).includes(:source_file).to_a
      marks = @mode == "warnings" ? Sarif::Overlay.new(@snapshot, nodes).call : {}
      nodes = nodes.select { |node| marks.dig(node.id, :severity) == @severity } if @mode == "warnings" && @severity.in?(Finding::SEVERITIES)
      ids = nodes.map(&:id)
      links = visible_links(ids)
      comparison = comparison_data
      parents = @snapshot.code_edges.where(kind: "contains", to_node_id: ids).pluck(:to_node_id, :from_node_id).to_h
      by_id = nodes.index_by(&:id)
      {
        data: { snapshot_id: @snapshot.id, level: @level, truncated: truncated || links.size > @limit * 10,
          scan_status: @mode == "warnings" ? Sarif::Overlay.status(@snapshot) : nil,
          nodes: nodes.map do |node|
            base = Serializer.node(node, by_id[parents[node.id]], parents[node.id])
            if comparison
              base[:change] = comparison.fetch(:by_key).dig(node.stable_key, :change)
            end
            base.merge(marks.fetch(node.id, {}))
          end + deleted_nodes(comparison, @limit - nodes.size),
          links: links.first(@limit * 10).map { |edge| Serializer.edge(*edge) } },
        meta: { total_nodes:, total_links: links.size, limit: @limit }
      }
    end

    private

    def comparison_data
      return unless @mode == "diff" && @from_snapshot_id.present?

      data = Git::SnapshotDiff.new(@snapshot.project, @from_snapshot_id, @snapshot.id).call
      data.merge(by_key: data[:changes].index_by { |entry| entry[:stable_key] })
    end

    def deleted_nodes(comparison, remaining)
      return [] unless comparison && remaining.positive?

      keys = comparison[:changes].select { |entry| entry[:change] == "deleted" }.pluck(:stable_key)
      old = @snapshot.project.snapshots.find(comparison[:from_snapshot_id])
      scope = old.code_nodes.where(stable_key: keys)
      scope = scope.where(kind: "file") if @level == "file"
      scope = scope.where(kind: GROUPED_KINDS) if @level == "directory"
      scope = scope.where(language: @languages) if @languages
      scope = scope.where(kind: @kinds) if @kinds
      scope.order(:stable_key).limit(remaining).includes(:source_file).map do |node|
        info = Serializer.node(node)
        info.merge(id: "removed-#{info[:id]}", file_id: nil, change: "deleted")
      end
    end

    def split(value, allowed)
      value.to_s.split(",") & allowed unless value.nil?
    end

    def node_scope
      scope = @snapshot.code_nodes
      case @level
      when "file"
        scope = scope.where(kind: %w[directory file])
      when "directory"
        scope = scope.where(kind: GROUPED_KINDS)
        if @focus&.kind_directory?
          prefix = "#{CodeNode.sanitize_sql_like(@focus.qualified_name)}/%"
          file_ids = @snapshot.source_files.where("source_files.path LIKE ?", prefix).select(:id)
          scope = scope.where(id: @focus.id).or(scope.where(source_file_id: file_ids))
        end
      when "symbol"
        if @focus&.source_file_id
          scope = scope.where(source_file_id: @focus.source_file_id)
        end
      end
      scope = scope.where(language: @languages + [ nil ]) if @languages
      scope = scope.where(kind: @kinds) if @kinds
      scope
    end

    def visible_links(ids)
      return [] if ids.empty?

      scope = @snapshot.code_edges
      scope = scope.where(kind: @edge_kinds) if @edge_kinds
      if @level != "file"
        return scope.where(from_node_id: ids, to_node_id: ids)
          .order(:from_node_id, :to_node_id, :kind).limit(@limit * 10 + 1)
          .pluck(:from_node_id, :to_node_id, :kind, :confidence)
      end

      from = "COALESCE(source_files_as_nodes.id, code_edges.from_node_id)"
      to = "COALESCE(target_files_as_nodes.id, code_edges.to_node_id)"
      scope.joins(<<~SQL.squish)
        JOIN code_nodes AS source_nodes ON source_nodes.id = code_edges.from_node_id
        JOIN code_nodes AS target_nodes ON target_nodes.id = code_edges.to_node_id
        LEFT JOIN code_nodes AS source_files_as_nodes ON source_files_as_nodes.snapshot_id = code_edges.snapshot_id
          AND source_files_as_nodes.kind = 'file' AND source_files_as_nodes.source_file_id = source_nodes.source_file_id
        LEFT JOIN code_nodes AS target_files_as_nodes ON target_files_as_nodes.snapshot_id = code_edges.snapshot_id
          AND target_files_as_nodes.kind = 'file' AND target_files_as_nodes.source_file_id = target_nodes.source_file_id
      SQL
        .where("#{from} IN (?) AND #{to} IN (?) AND #{from} <> #{to}", ids, ids)
        .distinct.order(Arel.sql("#{from}, #{to}, code_edges.kind"))
        .limit(@limit * 10 + 1)
        .pluck(Arel.sql(from), Arel.sql(to), :kind, :confidence)
    end
  end
end
