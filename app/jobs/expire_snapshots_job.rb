class ExpireSnapshotsJob < ApplicationJob
  queue_as :maintenance

  def perform
    Snapshot.where(status: Snapshot::READY_STATES + [ "failed" ]).canonical_only
      .where(finished_at: ...WorkspaceSetting.retention_days.days.ago).find_each do |snapshot|
        DataRemoval.snapshot!(snapshot)
      rescue ApplicationError => error
        Rails.logger.warn("snapshot_id=#{snapshot.id} retention_error=#{error.code}")
      end
  end
end
