module Graph
  module Serializer
    module_function

    def node(node, parent = nil, parent_id = nil)
      coords = seed_position(node.stable_key)
      if parent
        coords = coords.zip(seed_position(parent.stable_key)).map { |offset, origin| (origin + offset / 3).round(2) }
      end
      x, y, z = coords
      { id: graph_id(node.id), stable_key: node.stable_key, label: node.name, kind: node.kind,
        language: node.language, size: node.metrics.fetch("loc", 0), severity: nil, x:, y:, z:,
        parent_id: parent_id && graph_id(parent_id), file_id: node.source_file_id,
        path: node.source_file&.path || node.qualified_name }
    end

    def edge(from, to, kind, confidence)
      { source: graph_id(from), target: graph_id(to), kind:, confidence: }
    end

    def graph_id(id)
      "n#{id}"
    end

    def seed_position(key)
      key.scan(/.{4}/).first(3).map { |part| (part.to_i(16) / 65_535.0 * 240 - 120).round(2) }
    end
  end
end
