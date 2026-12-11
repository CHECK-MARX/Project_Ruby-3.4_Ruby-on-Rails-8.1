require_relative "boot"

require "rails"
require "active_model/railtie"
require "active_job/railtie"
require "active_record/railtie"
require "action_controller/railtie"
require "action_view/railtie"
require "rails/test_unit/railtie"

Bundler.require(*Rails.groups)

module CodeUniverse
  class Application < Rails::Application
    config.load_defaults 8.1
    config.i18n.default_locale = :ja
    config.time_zone = "Tokyo"
    config.autoload_lib(ignore: %w[assets tasks])
    config.active_job.queue_adapter = :solid_queue
    config.action_controller.wrap_parameters_by_default = false
    config.session_store :cookie_store, key: "_code_universe", same_site: :lax, httponly: true
  end
end
