module Analysis
  class ReferenceResolver
    TYPES = %w[class module namespace interface enum struct type].freeze

    attr_reader :unresolved_count

    def initialize(snapshot)
      @snapshot = snapshot
      @by_uid = {}
      @by_path = {}
      @path_by_file = {}
      @by_name = Hash.new { |map, key| map[key] = [] }
      @unresolved_count = 0
      index
    end

    def resolve!(path)
      edges = []
      unresolved = []
      Jsonl.each(path) do |record|
        next unless record["type"] == "reference"

        id, language = @by_uid.fetch(record["source_uid"])
        ids = candidates(record, language).uniq
        if ids.one? && ids.first != id
          edges << { snapshot_id: @snapshot.id, from_node_id: id, to_node_id: ids.first,
            kind: record["kind"], confidence: "exact", details: record.slice("raw_target", "line") }
        else
          reason = ids.size > 1 ? "ambiguous" : (ids.one? ? "self_reference" : "not_found")
          unresolved << { snapshot_id: @snapshot.id, source_node_id: id,
            raw_target: record["raw_target"], kind: record["kind"], line: record["line"], reason: }
          @unresolved_count += 1
        end
        flush(edges, unresolved) if edges.size + unresolved.size >= 1_000
      end
      flush(edges, unresolved)
    end

    private

    def index
      @snapshot.code_nodes.in_batches(of: 2_000) do |nodes|
        nodes.pluck(:id, :stable_key, :kind, :language, :qualified_name, :source_file_id).each do |id, uid, kind, language, name, file_id|
          @by_uid[uid] = [ id, language ]
          if kind == "file"
            @by_path[name] = id
            @path_by_file[file_id] = name
          end
          @by_name[[ language, name ]] << [ id, file_id ] if kind.in?(TYPES)
        end
      end
    end

    def candidates(record, language)
      path = record["target_path"]
      name = record["target_name"]
      if name
        return @by_name.fetch([ language, name ], []).filter_map do |id, file_id|
          id if path.nil? || @path_by_file[file_id] == path
        end
      end
      return [] unless path

      import_paths(path, language).filter_map { |candidate| @by_path[candidate] }
    end

    def import_paths(path, language)
      return [ path ] if File.extname(path).present?

      case language
      when "python"
        [ "#{path}.py", "#{path}/__init__.py" ]
      when "rust"
        [ "#{path}.rs", "#{path}/mod.rs" ]
      when "javascript", "typescript"
        extensions = language == "typescript" ? %w[.ts .tsx .js .jsx .mjs .cjs] : %w[.js .jsx .mjs .cjs]
        extensions.flat_map { |suffix| [ "#{path}#{suffix}", "#{path}/index#{suffix}" ] }
      else
        [ path ]
      end
    end

    def flush(edges, unresolved)
      CodeEdge.insert_all(edges, unique_by: :code_edges_identity) if edges.any?
      UnresolvedReference.insert_all!(unresolved) if unresolved.any?
      edges.clear
      unresolved.clear
    end
  end
end
