require "securerandom"

class ProjectRegistration
  def initialize(actor:, attributes:, upload:, windows_folder: nil)
    @actor = actor
    @attributes = attributes
    @upload = upload
    @windows_folder = windows_folder
  end

  def call
    name = @attributes[:name].to_s
    project = Project.new(name:, slug: next_slug(name), source_kind: @windows_folder ? "mounted" : @attributes[:source_kind], created_by: @actor,
      language_overrides: @attributes[:language_overrides]&.to_h || {})
    if project.mounted? && !@windows_folder
      project.source_locator = MountedSource.find(@attributes[:source_id]).id.to_s
    elsif project.archive?
      project.source_locator = SecureRandom.uuid
      @archive_path = SourceImport::Storage.archive_path(project.source_locator)
      SourceImport::Storage.save_archive(@upload, project.source_locator)
    end
    Project.transaction do
      if @windows_folder
        source = MountedSource.find_or_create_by!(relative_path: @windows_folder.relative_path) { |entry| entry.name = @windows_folder.name }
        project.source_locator = source.id.to_s
      end
      project.save!
      AuditEvent.record!("project.created", project, actor: @actor)
    end
    project
  rescue StandardError
    FileUtils.rm_f(@archive_path) if @archive_path
    raise
  end

  private

  def next_slug(name)
    base = name.tr("_", " ").parameterize.first(62).delete_suffix("-").presence || "project"
    available = base
    while Project.exists?(slug: available)
      available = "#{base}-#{SecureRandom.hex(4)}"
    end
    available
  end
end
