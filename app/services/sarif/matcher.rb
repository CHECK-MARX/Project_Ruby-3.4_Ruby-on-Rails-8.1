module Sarif
  class Matcher
    def initialize(snapshot)
      @snapshot = snapshot
      @files = snapshot.source_files.pluck(:path, :id, :line_count).to_h { |path, id, lines| [ path, [ id, lines ] ] }
      @nodes = {}
    end

    def match(path, line)
      file_id, line_count = @files.fetch(path, [])
      return {} unless file_id

      code_node_id = if line && line <= line_count
        nodes_for(file_id).find { |_id, first, last| line.between?(first, last) }&.first
      end
      { source_file_id: file_id, code_node_id: }
    end

    private

    def nodes_for(file_id)
      @nodes[file_id] ||= @snapshot.code_nodes.where(source_file_id: file_id)
        .where.not(kind: %w[file directory]).where.not(start_line: nil).where.not(end_line: nil)
        .order(Arel.sql("end_line - start_line ASC, CASE WHEN kind = 'method' THEN 0 ELSE 1 END"), :stable_key)
        .pluck(:id, :start_line, :end_line)
    end
  end
end
