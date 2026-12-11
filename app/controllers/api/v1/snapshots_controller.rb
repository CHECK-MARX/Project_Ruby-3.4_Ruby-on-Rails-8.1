module Api
  module V1
    class SnapshotsController < BaseController
      before_action :require_admin, only: %i[create destroy]
      rate_limit to: 20, within: 1.minute, by: -> { Current.user.id }, only: :create,
        with: -> { raise_request_limit }

      def index
        project = find_project(params[:project_id])
        render_page(project.snapshots.canonical_only.order(created_at: :desc, id: :desc)) { |snapshot| Presentation.snapshot(snapshot) }
      end

      def create
        project = find_project(params[:project_id])
        source = require_object(:source).permit(:kind, :revision)
        snapshot = SnapshotRequest.new(project:, request_key: params[:request_key], source_kind: source[:kind],
          force: params[:force], revision: source[:revision], actor: Current.user).call
        render json: { data: Presentation.snapshot(snapshot), links: { self: api_v1_snapshot_path(snapshot) } }, status: :accepted
      end

      def show
        snapshot = find_snapshot(params[:id])
        diagnostics = snapshot.parse_diagnostics.order(:id).limit(100).map do |diagnostic|
          diagnostic.slice(:path, :code, :level, :message, :line)
        end
        render json: { data: Presentation.snapshot(snapshot).merge(diagnostics:) }
      end

      def destroy
        DataRemoval.snapshot!(find_snapshot(params[:id]), actor: Current.user)
        head :no_content
      end
    end
  end
end
