class ComparisonsController < ApplicationController
  def show
    @project = find_project(params[:id])
    @snapshots = @project.snapshots.ready.canonical_only.order(created_at: :desc, id: :desc).limit(100)
    @from = params[:from].presence || @snapshots.second&.id
    @to = params[:to].presence || @snapshots.first&.id
    if @from && @to
      @comparison = Git::SnapshotDiff.new(@project, @from, @to).call
    end
  end
end
