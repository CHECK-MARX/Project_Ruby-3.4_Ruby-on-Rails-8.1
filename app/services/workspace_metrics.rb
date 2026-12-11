require "find"

class WorkspaceMetrics
  def call
    since = 24.hours.ago
    snapshots = Snapshot.where(created_at: since..)
    analyzed = snapshots.ready.canonical_only
    records = analyzed.pluck(:started_at, :finished_at, :stats)
    elapsed = records.filter_map { |started, finished, _| (finished - started) if started && finished }
    references = records.sum { |_, _, stats| stats.fetch("reference_count", 0) }
    unresolved = records.sum { |_, _, stats| stats.fetch("unresolved_reference_count", 0) }

    {
      requests: AuditEvent.where(action: "snapshot.requested", created_at: since..).count,
      completed: snapshots.completed.count, partial: snapshots.partial.count, failed: snapshots.failed.count,
      average_seconds: elapsed.empty? ? nil : (elapsed.sum / elapsed.size).round(2),
      total_bytes: storage_size,
      unresolved_pct: references.zero? ? nil : (100.0 * unresolved / references).round(2),
      scan_imports: ScanImport.where(created_at: since..).count
    }
  end

  private

  def storage_size
    root = SourceImport::Storage.root
    return 0 unless root.directory?

    Find.find(root.to_s).sum do |path|
      stat = File.lstat(path)
      stat.file? ? stat.size : 0
    rescue Errno::ENOENT
      0
    end
  end
end
