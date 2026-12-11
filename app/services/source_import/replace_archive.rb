module SourceImport
  class ReplaceArchive
    def self.call(project, upload, actor)
      raise ApplicationError.new("INVALID_SOURCE", "ZIP のプロジェクトを選択してください。") unless project.archive?

      new_key = SecureRandom.uuid
      target = Storage.archive_path(new_key)
      Project.transaction do
        project.with_lock do
          DataRemoval.busy! if project.snapshots.active.exists?
          if Storage.archive_path(project.source_locator).exist?
            raise ApplicationError.new("ARCHIVE_EXISTS", "このプロジェクトには既に ZIP が登録されています。")
          end

          Storage.save_archive(upload, new_key)
          project.update!(source_locator: new_key)
          AuditEvent.record!("project.archive_replaced", project, actor:)
        end
      end
    rescue StandardError
      FileUtils.rm_f(target) if target
      raise
    end
  end
end
