module Api
  module V1
    class NodesController < BaseController
      before_action :find_ready_snapshot

      def index
        scope = @snapshot.code_nodes.left_joins(:source_file).includes(:source_file).order(:stable_key)
        if params[:q].present?
          match = "%#{CodeNode.sanitize_sql_like(params[:q].to_s.first(120))}%"
          scope = scope.where("code_nodes.qualified_name ILIKE :match OR source_files.path ILIKE :match", match:)
        end
        languages = params[:languages].to_s.split(",") & SourceFile::LANGUAGES
        scope = scope.where(language: languages) if params.key?(:languages)
        kinds = params[:node_kinds].to_s.split(",") & CodeNode::KINDS
        scope = scope.where(kind: kinds) if params.key?(:node_kinds)
        render_page(scope) { |node| Graph::Serializer.node(node).merge(qualified_name: node.qualified_name) }
      end

      def show
        node = @snapshot.code_nodes.find(params[:node_id].to_s.delete_prefix("n"))
        render json: { data: Graph::NodeDetails.new(node).call }
      end

      private

      def find_ready_snapshot
        @snapshot = find_snapshot(params[:snapshot_id])
        @snapshot.ensure_ready!
      end
    end
  end
end
