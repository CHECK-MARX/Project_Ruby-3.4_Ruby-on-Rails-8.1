module Graph
  class NodeDetails
    RELATED_LIMIT = 100

    def initialize(node)
      @node = node
    end

    def call
      from = @node.outgoing_edges.includes(:to_node).order(:kind, :to_node_id).limit(RELATED_LIMIT)
      to = @node.incoming_edges.includes(:from_node).order(:kind, :from_node_id).limit(RELATED_LIMIT)
      parent = to.find(&:kind_contains?)&.from_node
      Serializer.node(@node, parent, parent&.id).merge(
        qualified_name: @node.qualified_name, start_line: @node.start_line, end_line: @node.end_line,
        scan_status: Sarif::Overlay.status(@node.snapshot),
        findings: findings.map { |finding| Presentation.finding(finding) },
        line_count: @node.source_file&.line_count, related_count: @node.outgoing_edges.count + @node.incoming_edges.count,
        relations: from.map { |edge| relation(edge, edge.to_node, "out") } +
          to.map { |edge| relation(edge, edge.from_node, "in") }
      )
    end

    private

    def findings
      return Finding.none unless @node.source_file_id

      scope = @node.snapshot.findings.where(source_file_id: @node.source_file_id).order(:line, :id)
      if @node.kind_file?
        scope.limit(25)
      elsif @node.start_line && @node.end_line
        scope.where(line: @node.start_line..@node.end_line).limit(25)
      else
        Finding.none
      end
    end

    def relation(edge, node, direction)
      { id: Serializer.graph_id(node.id), label: node.name, kind: edge.kind, direction:,
        confidence: edge.confidence, line: edge.details["line"] }
    end
  end
end
