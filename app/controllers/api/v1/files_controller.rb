module Api
  module V1
    class FilesController < BaseController
      def content
        snapshot = find_snapshot(params[:id])
        snapshot.ensure_ready!
        file = snapshot.source_files.find(params[:file_id])
        options = params.permit(:start_line, :end_line)
        render json: { data: SourceImport::FileContent.new(file, options[:start_line], options[:end_line]).call }
      end
    end
  end
end
