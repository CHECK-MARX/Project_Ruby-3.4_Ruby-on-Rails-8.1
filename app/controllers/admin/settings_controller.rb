module Admin
  class SettingsController < ApplicationController
    before_action :require_admin

    def show
      @settings = WorkspaceSetting.find_or_initialize_by(id: 1)
      @sources = MountedSource.order(:name)
      @users = User.order(:email_address).limit(100)
      @audit = AuditEvent.order(created_at: :desc, id: :desc).limit(30).includes(:actor)
      @metrics = WorkspaceMetrics.new.call
    end

    def directories
      @directory = params[:directory]
      @entries = SourceImport::Mount.directories(@directory)
      @parent = @directory&.rpartition("/")&.first.presence
      render layout: false
    rescue ApplicationError
      @directory_unavailable = true
      render layout: false, status: :unprocessable_content
    end

    def retention
      settings = WorkspaceSetting.find_or_initialize_by(id: 1)
      settings.update!(retention_days: params[:retention_days])
      AuditEvent.record!("settings.retention_updated", settings, actor: Current.user,
        payload: { retention_days: settings.retention_days })
      redirect_to admin_settings_path, notice: "保存期間を更新しました。", status: :see_other
    rescue ActiveRecord::RecordInvalid
      redirect_to admin_settings_path, alert: "保存期間は1〜365日で入力してください。", status: :see_other
    end

    def register_source
      source = MountedSource.new(require_object(:mounted_source).permit(:name, :relative_path))
      SourceImport::Mount.resolve!(source)
      source.save!
      AuditEvent.record!("mount.registered", source, actor: Current.user)
      redirect_to admin_settings_path, notice: "読み取り専用ソースを登録しました。", status: :see_other
    rescue ActiveRecord::RecordInvalid
      redirect_to admin_settings_path, alert: "ソース名と登録パスを確認してください。", status: :see_other
    end

    def create_user
      attributes = require_object(:user)
      role = attributes[:role].to_s
      raise ApplicationError.new("INVALID_ROLE", "ロールを選択してください。") unless User.roles.key?(role)

      user = User.create!(attributes.permit(:email_address, :password).merge(role: role))
      AuditEvent.record!("user.created", user, actor: Current.user)
      redirect_to admin_settings_path, notice: "アカウントを作成しました。", status: :see_other
    rescue ActiveRecord::RecordInvalid
      redirect_to admin_settings_path, alert: "メールアドレス、ロール、12文字以上のパスワードを確認してください。", status: :see_other
    end

    def update_user
      user = User.find(params[:id])
      if user == Current.user
        raise ApplicationError.new("ROLE_NOT_CHANGED", "自分のロールは変更できません。")
      end

      User.transaction do
        User.admin.order(:id).lock.load
        Current.user.reload
        require_admin
        user.update!(role: params[:role])
        user.sessions.delete_all
        AuditEvent.record!("user.role_updated", user, actor: Current.user)
      end
      redirect_to admin_settings_path, notice: "ロールを変更しました。", status: :see_other
    rescue ActiveRecord::RecordInvalid
      redirect_to admin_settings_path, alert: "ロールを選択してください。", status: :see_other
    end
  end
end
