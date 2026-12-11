module Api
  module V1
    class BaseController < ApplicationController
      rescue_from ActiveRecord::RecordNotFound, with: :not_found
      rescue_from ActiveRecord::RecordInvalid, with: :invalid_record
      rescue_from ActionDispatch::Http::Parameters::ParseError, with: :invalid_parameters
      rescue_from ActionController::InvalidAuthenticityToken, with: :invalid_csrf

      private

      def request_authentication
        render_application_error(ApplicationError.new("UNAUTHENTICATED", "ログインしてください。", status: :unauthorized))
      end

      def render_application_error(error)
        render json: { error: { code: error.code, message: error.message, details: error.details } },
          status: error.status
      end

      def not_found
        render_application_error(ApplicationError.new("NOT_FOUND", "対象が見つかりません。", status: :not_found))
      end

      def invalid_record(error)
        render_application_error(ApplicationError.new("INVALID_RECORD", "入力内容を確認してください。",
          details: { fields: error.record.errors.attribute_names }))
      end

      def invalid_csrf
        render_application_error(ApplicationError.new("INVALID_CSRF", "セッションを更新してから再試行してください。", status: :forbidden))
      end

      def pagination
        page = params[:page].to_s.to_i.clamp(1, 1_000_000)
        per_page = params[:per_page].present? ? params[:per_page].to_s.to_i.clamp(1, 100) : 25
        [ page, per_page ]
      end

      def render_page(scope, extra_meta: {})
        page, per_page = pagination
        records = scope.offset((page - 1) * per_page).limit(per_page)
        render json: { data: records.map { |record| yield record },
          meta: { page:, per_page:, total: scope.count }.merge(extra_meta) }
      end
    end
  end
end
