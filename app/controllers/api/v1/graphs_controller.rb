module Api
  module V1
    class GraphsController < BaseController
      def show
        options = params.permit(:level, :languages, :node_kinds, :edge_kinds, :limit, :focus, :mode, :severity, :from)
        graph = Graph::Query.new(find_snapshot(params[:id]), options)
        render body: graph.json, content_type: "application/json"
      end
    end
  end
end
