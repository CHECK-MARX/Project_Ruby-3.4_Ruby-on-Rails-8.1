class SnapshotRequest
  def initialize(project:, request_key:, source_kind:, force: false, revision: nil, actor: nil)
    @project = project
    @request_key = request_key.to_s.downcase
    @source_kind = source_kind
    @revision = revision.presence
    @force = ActiveModel::Type::Boolean.new.cast(force) || false
    @actor = actor
  end

  def call
    valid_source = (@source_kind == "current" && @revision.nil?) ||
      (@source_kind == "commit" && @project.mounted? && Snapshot::COMMIT.match?(@revision.to_s))
    unless Snapshot::UUID.match?(@request_key) && valid_source
      raise ApplicationError.new("INVALID_SNAPSHOT_REQUEST", "request_key と解析対象を確認してください。")
    end

    @project.with_lock do
      existing = existing_request
      next existing.canonical if existing

      snapshot = reusable_snapshot
      unless snapshot
        if @project.archive? && !SourceImport::Storage.archive_path(@project.source_locator).exist?
          raise ApplicationError.new("ARCHIVE_MISSING", "解析する ZIP を登録してください。")
        end
        snapshot = @project.snapshots.create!(request_key: @request_key, force: @force, revision: @revision)
        AnalyzeSnapshotJob.perform_later(snapshot.id, @project.id)
        AuditEvent.record!("snapshot.requested", snapshot, actor: @actor)
      end
      SnapshotRequestKey.create!(snapshot:, request_key: @request_key)
      snapshot
    end
  rescue ActiveRecord::RecordNotUnique
    existing_request&.canonical ||
      raise(ApplicationError.new("DUPLICATE_REQUEST_KEY", "このリクエストキーは既に使用されています。"))
  end

  private

  def existing_request
    key_record = SnapshotRequestKey.joins(:snapshot).where(snapshots: { project_id: @project.id }).find_by(request_key: @request_key)
    key_record&.snapshot || @project.snapshots.find_by(request_key: @request_key)
  end

  def reusable_snapshot
    return if @force || (@project.mounted? && !@revision)

    @project.snapshots.where(revision: @revision, duplicate_of_id: nil).where(
      "status IN (?) OR (status IN (?) AND analyzer_version = ?)",
      Snapshot::ACTIVE_STATES, Snapshot::READY_STATES, Analysis::Jsonl::VERSION
    ).order(created_at: :desc).first
  end
end
