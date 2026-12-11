class UniversesController < ApplicationController
  def show
    @snapshot = find_snapshot(params[:id])
    @snapshot.ensure_ready!
    @project = @snapshot.project
    @snapshots = @project.snapshots.ready.canonical_only.order(created_at: :desc, id: :desc).limit(100)
    @history = Git::History.new(@project).call if @project.mounted?
  rescue ApplicationError => error
    raise unless @snapshot&.ready?

    @history_error = error.message
  end
end
