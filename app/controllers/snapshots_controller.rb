class SnapshotsController < ApplicationController
  before_action :require_admin
  rate_limit to: 20, within: 1.minute, by: -> { Current.user.id }, only: :create,
    with: -> { raise_request_limit }

  def create
    project = find_project(params[:project_id])
    SnapshotRequest.new(project:, request_key: params[:request_key],
      source_kind: params[:revision].present? ? "commit" : "current", force: params[:force],
      revision: params[:revision], actor: Current.user).call
    redirect_to project_path(project), notice: "解析を受け付けました。", status: :see_other
  end

  def destroy
    snapshot = find_snapshot(params[:id])
    project = snapshot.project
    DataRemoval.snapshot!(snapshot, actor: Current.user)
    redirect_to project_path(project), notice: "スナップショットを削除しました。", status: :see_other
  end
end
