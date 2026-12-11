require "csv"

module Api
  module V1
    class ExportsController < BaseController
      def show
        snapshot = find_snapshot(params[:id])
        snapshot.ensure_ready!
        data = Presentation.snapshot(snapshot).slice(:id, :project_id, :status, :revision, :created_at, :elapsed_seconds)
        data[:languages] = snapshot.stats.fetch("language_stats", {})
        data[:counts] = snapshot.stats.slice("file_count", "symbol_count", "reference_count", "diagnostic_count",
          "unsupported_count", "unresolved_reference_count")
        data[:edges] = snapshot.code_edges.group(:kind).count
        data[:findings] = snapshot.findings.group(:severity).count
        if params[:format] == "csv" || params[:type] == "csv"
          csv = CSV.generate do |rows|
            rows << %w[section key value]
            data.each do |key, value|
              if value.is_a?(Hash)
                value.each { |subkey, count| rows << [ key, subkey, count ] }
              else
                rows << [ "snapshot", key, value ]
              end
            end
          end
          send_data csv, filename: "snapshot-#{snapshot.id}-summary.csv", type: "text/csv; charset=utf-8"
        else
          render json: { data: }
        end
      end
    end
  end
end
