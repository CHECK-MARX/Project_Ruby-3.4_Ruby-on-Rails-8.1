class FindingsController < ApplicationController
  before_action :require_admin, only: :create
  rate_limit to: 20, within: 1.minute, by: -> { Current.user.id }, only: :create,
    with: -> { raise_request_limit }

  def index
    @snapshot = find_snapshot(params[:id])
    @snapshot.ensure_ready!
    @status = Sarif::Overlay.status(@snapshot)
    @scans = @snapshot.scan_imports.order(created_at: :desc).limit(25)
    @severity = params[:severity].to_s
    scope = @snapshot.findings.includes(:source_file, :scan_import).order(created_at: :desc, id: :desc)
    scope = scope.where(severity: @severity) if @severity.in?(Finding::SEVERITIES)
    @page = params[:page].to_i.clamp(1, 10_000)
    @findings = scope.offset((@page - 1) * 50).limit(51)
    @file_nodes = @snapshot.code_nodes.where(kind: "file", source_file_id: @findings.map(&:source_file_id).compact)
      .pluck(:source_file_id, :id).to_h
  end

  def create
    snapshot = find_snapshot(params[:id])
    Sarif::Submission.new(snapshot, params[:sarif_file], Current.user).call
    redirect_to findings_snapshot_path(snapshot), notice: "SARIF の取り込みを受け付けました。", status: :see_other
  end
end
