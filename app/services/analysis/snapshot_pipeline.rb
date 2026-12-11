module Analysis
  class SnapshotPipeline
    def initialize(snapshot)
      @snapshot = snapshot
    end

    def call
      return unless claim

      @snapshot.reload
      Rails.logger.info("snapshot_id=#{@snapshot.id} status=preparing")
      SourceImport::Storage.with_workspace(@snapshot) do |workspace|
        source = File.join(workspace, "source")
        Dir.mkdir(source, 0o700)
        extracted = copy_source(source)
        @snapshot.update!(status: :analyzing, progress: 15)

        output = Runner.new(@snapshot, source, workspace).run
        @snapshot.update!(status: :importing, progress: 85)
        ingestor = JsonlIngestor.new(@snapshot, source, extracted)
        import_results(ingestor, output, source, extracted)
      end
      elapsed_ms = ((@snapshot.finished_at - @snapshot.started_at) * 1_000).round
      Rails.logger.info("snapshot_id=#{@snapshot.id} status=#{@snapshot.status} elapsed_ms=#{elapsed_ms} file_count=#{@snapshot.stats['file_count']}")
    rescue ApplicationError => error
      fail_snapshot(error.code)
    rescue StandardError => error
      Rails.logger.error("snapshot_id=#{@snapshot.id} exception=#{error.class.name}")
      fail_snapshot("ANALYSIS_FAILED")
    end

    private

    def copy_source(source)
      project = @snapshot.project
      if project.archive?
        SourceImport::Archive.new(SourceImport::Storage.archive_path(project.source_locator), source).extract!
      elsif @snapshot.revision
        Git::ArchiveReader.new(project.mounted_source, @snapshot.revision, source).extract!
      else
        SourceImport::Local.new(project.mounted_source, source).extract!
      end
    end

    def import_results(ingestor, output, source, extracted)
      duplicate = nil
      @snapshot.project.with_lock do
        Snapshot.transaction(requires_new: true) do
          stats = ingestor.import!(output)
          duplicate = equivalent_snapshot(ingestor)
          raise ActiveRecord::Rollback if duplicate

          (extracted - ingestor.paths).each { |path| FileUtils.rm_f(File.join(source, path)) }
          SourceImport::Storage.publish_snapshot(source, @snapshot)
          @published = true
          @snapshot.update!(status: ingestor.partial? ? :partial : :completed,
            source_digest: ingestor.digest, analyzer_version: ingestor.version,
            stats:, progress: 100, finished_at: Time.current)
          AuditEvent.record!("snapshot.completed", @snapshot, payload: { file_count: stats["file_count"] })
        end
        if duplicate
          @snapshot.update!(status: duplicate.status, duplicate_of: duplicate, stats: duplicate.stats,
            progress: 100, finished_at: Time.current)
          AuditEvent.record!("snapshot.reused", @snapshot, payload: { snapshot_id: duplicate.id })
        end
      end
    end

    def equivalent_snapshot(ingestor)
      return if @snapshot.force?

      @snapshot.project.snapshots.ready.canonical_only
        .find_by(source_digest: ingestor.digest, analyzer_version: ingestor.version, revision: @snapshot.revision)
    end

    def claim
      now = Time.current
      Snapshot.where(id: @snapshot.id, status: "queued").update_all(
        status: "preparing", started_at: now, updated_at: now, progress: 5
      ) == 1
    end

    def fail_snapshot(code)
      @snapshot.reload
      if @snapshot.active?
        SourceImport::Storage.remove_snapshot(@snapshot) if @published
        @snapshot.update!(status: :failed, error_code: code, stats: {}, finished_at: Time.current)
        AuditEvent.record!("snapshot.failed", @snapshot, payload: { error_code: code })
      end
      Rails.logger.warn("snapshot_id=#{@snapshot.id} status=#{@snapshot.status} error_code=#{code}")
    end
  end
end
