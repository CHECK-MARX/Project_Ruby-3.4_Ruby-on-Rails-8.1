class SessionsController < ApplicationController
  allow_unauthenticated_access only: %i[new create]
  rate_limit to: 10, within: 3.minutes, only: :create,
    with: -> { render "shared/error", locals: { message: "しばらく待ってから再試行してください。" }, status: :too_many_requests }

  def new
    redirect_to projects_path if authenticated?
  end

  def create
    user = User.authenticate_by(params.permit(:email_address, :password))
    if user
      destination = after_authentication_url
      terminate_session if resume_session
      reset_session
      start_new_session_for(user)
      redirect_to destination, status: :see_other
    else
      redirect_to new_session_path, alert: "メールアドレスまたはパスワードを確認してください。", status: :see_other
    end
  end

  def destroy
    terminate_session
    reset_session
    redirect_to new_session_path, status: :see_other
  end
end
