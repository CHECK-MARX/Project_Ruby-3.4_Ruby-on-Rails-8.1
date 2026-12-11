module Sarif
  class Overlay
    def self.status(snapshot)
      return "imported" if snapshot.findings.exists?
      return "imported_empty" if snapshot.scan_imports.completed.exists?

      "not_imported"
    end

    def initialize(snapshot, nodes)
      @snapshot = snapshot
      @nodes = nodes
      @marks = {}
    end

    def call
      directories = @nodes.select(&:kind_directory?).index_by(&:qualified_name)
      files = @nodes.reject(&:kind_directory?).group_by(&:source_file_id)
      scope = @snapshot.findings.where.not(source_file_id: nil).left_joins(:source_file)
      scope = scope.where(source_file_id: files.keys) if directories.empty?
      scope.in_batches(of: 2_000) do |batch|
        batch.pluck("source_files.path", :source_file_id, :code_node_id, :severity, :line).each do |path, file_id, node_id, severity, line|
          each_directory(path) { |parent| mark(directories[parent]&.id, severity, false) }
          files.fetch(file_id, []).each do |node|
            direct = node.id == node_id || (node.kind_file? && node_id.nil?)
            in_range = line && node.start_line && node.end_line && line.between?(node.start_line, node.end_line)
            mark(node.id, severity, direct) if direct || node.kind_file? || in_range
          end
        end
      end
      @marks
    end

    private

    def each_directory(path)
      return unless path
      parent = File.dirname(path)
      while parent != "."
        yield parent
        parent = File.dirname(parent)
      end
    end

    def mark(id, severity, direct)
      return unless id

      mark = @marks[id] ||= { severity: severity, direct_findings: 0, descendant_findings: 0 }
      if Finding::SEVERITIES.index(severity) < Finding::SEVERITIES.index(mark[:severity])
        mark[:severity] = severity
      end
      key = direct ? :direct_findings : :descendant_findings
      mark[key] += 1
    end
  end
end
