module Api
  module V1
    class HistoryController < BaseController
      def index
        render json: { data: Git::History.new(find_project(params[:id])).call }
      end

      def compare
        project = find_project(params[:id])
        render json: { data: Git::SnapshotDiff.new(project, params[:from], params[:to]).call }
      end
    end
  end
end
