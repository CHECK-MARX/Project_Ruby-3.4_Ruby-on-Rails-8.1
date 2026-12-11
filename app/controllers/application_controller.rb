class ApplicationController < ActionController::Base
  include Authentication

  prepend_before_action :prevent_private_cache
  rescue_from ApplicationError, with: :render_application_error
  rescue_from ActionController::ParameterMissing, with: :invalid_parameters

  private

  def prevent_private_cache
    response.set_header("Cache-Control", "private, no-store")
  end

  def require_admin
    return if Current.user.admin?

    raise ApplicationError.new("FORBIDDEN", "管理者権限が必要です。", status: :forbidden)
  end

  def require_object(name)
    value = params[name]
    raise ActionController::ParameterMissing, name unless value.is_a?(ActionController::Parameters)

    value
  end

  def invalid_parameters
    render_application_error(ApplicationError.new("INVALID_PARAMETERS", "入力項目を確認してください。"))
  end

  def raise_request_limit
    response.set_header("Retry-After", "60")
    raise ApplicationError.new("RATE_LIMIT_EXCEEDED", "1分待ってから再試行してください。", status: :too_many_requests)
  end

  def projects_scope
    Project.all
  end

  def find_project(id)
    projects_scope.find(id)
  end

  def find_snapshot(id)
    Snapshot.where(project_id: projects_scope.select(:id)).find(id).canonical
  end

  def render_application_error(error)
    render "shared/error", locals: { message: error.message }, status: error.status
  end
end
