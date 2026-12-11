module DataRemoval
  module_function

  def snapshot!(snapshot, actor: nil)
    project = snapshot.project
    SourceImport::Removal.transaction do |files|
      project.with_lock do
        snapshot.with_lock do
          busy! if snapshot.active? || snapshot.scan_imports.where(status: %w[queued importing]).exists?
          files.remove(SourceImport::Storage.snapshot_path(snapshot))
          AuditEvent.record!("snapshot.deleted", snapshot, actor:)
          snapshot.destroy!
          if project.archive? && !project.snapshots.exists?
            files.remove(SourceImport::Storage.archive_path(project.source_locator))
          end
        end
      end
    end
  end

  def project!(project, actor)
    SourceImport::Removal.transaction do |files|
      project.with_lock do
        busy! if project.snapshots.active.exists? ||
          ScanImport.where(snapshot_id: project.snapshots.select(:id), status: %w[queued importing]).exists?
        project.snapshots.find_each { |snapshot| files.remove(SourceImport::Storage.snapshot_path(snapshot)) }
        files.remove(SourceImport::Storage.archive_path(project.source_locator)) if project.archive?
        AuditEvent.record!("project.deleted", project, actor:)
        project.destroy!
      end
    end
  end

  def busy!
    raise ApplicationError.new("RESOURCE_BUSY", "解析または取り込みが完了してから削除してください。", status: :conflict)
  end
end
