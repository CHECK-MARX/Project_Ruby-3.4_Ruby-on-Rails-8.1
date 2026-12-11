module Api
  module V1
    class ProjectsController < BaseController
      before_action :require_admin, only: %i[create destroy]

      def index
        render_page(projects_scope.order(created_at: :desc, id: :desc)) { |project| Presentation.project(project) }
      end

      def show
        render json: { data: Presentation.project(find_project(params[:id])) }
      end

      def create
        attributes = require_object(:project).permit(:name, :source_kind, :source_id, language_overrides: {})
        project = ProjectRegistration.new(actor: Current.user, attributes:, upload: params[:archive_file]).call
        render json: { data: Presentation.project(project) }, status: :created
      end

      def destroy
        project = find_project(params[:id])
        DataRemoval.project!(project, Current.user)
        head :no_content
      end
    end
  end
end
