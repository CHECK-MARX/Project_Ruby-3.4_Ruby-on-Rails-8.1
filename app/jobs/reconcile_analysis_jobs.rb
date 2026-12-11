class ReconcileAnalysisJobs < ApplicationJob
  queue_as :maintenance

  def perform
    cutoff = [ 30.minutes.to_i, SourceImport::Limits.analyzer_seconds * 2 + 60 ].max.seconds.ago
    Snapshot.where(status: %w[preparing analyzing importing], updated_at: ...cutoff).find_each do |snapshot|
      snapshot.project.with_lock do
        snapshot.reload
        next unless snapshot.active? && !snapshot.queued? && snapshot.updated_at < cutoff

        SourceImport::Storage.remove_snapshot(snapshot)
        prefix = SourceImport::Storage.root.join("work", "snapshot-#{snapshot.id}-*")
        Dir.glob(prefix).each { |path| FileUtils.remove_entry_secure(path) }
        snapshot.update!(status: :failed, finished_at: Time.current, error_code: "ANALYSIS_INTERRUPTED", stats: {})
        AuditEvent.record!("snapshot.failed", snapshot, payload: { error_code: "ANALYSIS_INTERRUPTED" })
      end
    end
    ScanImport.where(status: "importing", updated_at: ...cutoff).find_each do |scan|
      scan.with_lock do
        next unless scan.importing? && scan.updated_at < cutoff

        FileUtils.rm_f(Sarif::Submission.path(scan.storage_key))
        scan.update!(status: :failed, error_code: "SARIF_IMPORT_INTERRUPTED")
        AuditEvent.record!("sarif.failed", scan, actor: scan.imported_by, payload: { error_code: scan.error_code })
      end
    end
  end
end
