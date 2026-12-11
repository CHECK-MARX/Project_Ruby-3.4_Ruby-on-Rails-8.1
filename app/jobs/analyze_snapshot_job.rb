class AnalyzeSnapshotJob < ApplicationJob
  queue_as :analysis
  limits_concurrency to: 1, key: ->(_snapshot_id, project_id) { project_id }, duration: 30.minutes

  def perform(snapshot_id, _project_id)
    snapshot = Snapshot.find_by(id: snapshot_id)
    Analysis::SnapshotPipeline.new(snapshot).call if snapshot
  end
end
