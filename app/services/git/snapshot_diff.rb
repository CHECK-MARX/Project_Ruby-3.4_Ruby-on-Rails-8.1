module Git
  class SnapshotDiff
    LABELS = %w[added modified deleted].freeze

    def initialize(project, from, to)
      @from = project.snapshots.find(from).canonical
      @to = project.snapshots.find(to).canonical
      @from.ensure_ready!
      @to.ensure_ready!
    end

    def call
      before = node_index(@from)
      after = node_index(@to)
      changes = (before.keys | after.keys).sort.filter_map do |key|
        old = before[key]
        current = after[key]
        change = if old.nil?
          "added"
        elsif current.nil?
          "deleted"
        elsif old.content_sha256 != current.content_sha256
          "modified"
        end
        next unless change

        node = current || old
        { stable_key: key, kind: node.kind, label: node.name, language: node.language,
          path: node.source_file&.path, change:, node_id: current && Graph::Serializer.graph_id(current.id),
          previous_node_id: old && Graph::Serializer.graph_id(old.id) }
      end
      totals = changes.map { |change| change.fetch(:change) }.tally
      { from_snapshot_id: @from.id, to_snapshot_id: @to.id,
        summary: LABELS.index_with { |status| totals.fetch(status, 0) }, changes: }
    end

    private

    def node_index(snapshot)
      snapshot.code_nodes.where.not(kind: "directory").includes(:source_file).index_by(&:stable_key)
    end
  end
end
