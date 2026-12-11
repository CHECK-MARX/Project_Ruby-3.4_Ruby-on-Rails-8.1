module Api
  module V1
    class FindingsController < BaseController
      before_action :require_admin, only: :create
      rate_limit to: 20, within: 1.minute, by: -> { Current.user.id }, only: :create,
        with: -> { raise_request_limit }

      def index
        snapshot = find_snapshot(params[:id])
        snapshot.ensure_ready!
        scope = snapshot.findings.order(created_at: :desc, id: :desc)
        if params[:severity].to_s.in?(Finding::SEVERITIES)
          scope = scope.where(severity: params[:severity])
        end
        render_page(scope, extra_meta: { scan_status: Sarif::Overlay.status(snapshot) }) do |finding|
          Presentation.finding(finding)
        end
      end

      def create
        snapshot = find_snapshot(params[:id])
        scan = Sarif::Submission.new(snapshot, params[:sarif_file], Current.user).call
        render json: { data: { id: scan.id, snapshot_id: snapshot.id, status: scan.status } }, status: :accepted
      end
    end
  end
end
