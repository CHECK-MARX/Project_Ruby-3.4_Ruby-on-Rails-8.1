class ProjectsController < ApplicationController
  before_action :require_admin, only: %i[new create destroy replace_archive]

  def index
    @query = params[:q].to_s.first(120)
    @projects = projects_scope
    if @query.present?
      @projects = @projects.where("projects.name ILIKE ?", "%#{Project.sanitize_sql_like(@query)}%")
    end
    @projects = @projects.includes(:latest_snapshot).order(created_at: :desc, id: :desc).limit(100)
  end

  def new
    @project = Project.new(name: SourceImport::WindowsFolders.find(params[:windows_folder_id])&.name)
    @sources = MountedSource.order(:name)
  end

  def create
    attributes = require_object(:project).permit(:name, :source_kind, :source_id, :windows_folder_id, language_overrides: {})
    folder = SourceImport::WindowsFolders.find!(attributes[:windows_folder_id]) if attributes[:source_kind] == "folder"
    project = ProjectRegistration.new(actor: Current.user, attributes:, upload: params[:archive_file], windows_folder: folder).call
    redirect_to project_path(project), notice: "プロジェクトを登録しました。", status: :see_other
  rescue ActiveRecord::RecordInvalid => error
    @project = error.record
    @sources = MountedSource.order(:name)
    render :new, status: :unprocessable_content
  end

  def show
    @project = find_project(params[:id])
    @snapshots = @project.snapshots.canonical_only.order(created_at: :desc).limit(100)
    @request_key = SecureRandom.uuid
    @archive_available = !@project.archive? || SourceImport::Storage.archive_path(@project.source_locator).exist?
    @history = Git::History.new(@project).call if @project.mounted?
  rescue ApplicationError => error
    @history_error = error.message
  end

  def replace_archive
    project = find_project(params[:id])
    SourceImport::ReplaceArchive.call(project, params[:archive_file], Current.user)
    redirect_to project_path(project), notice: "ZIP を登録しました。", status: :see_other
  end

  def destroy
    project = find_project(params[:id])
    DataRemoval.project!(project, Current.user)
    redirect_to projects_path, notice: "プロジェクトを削除しました。", status: :see_other
  end
end
