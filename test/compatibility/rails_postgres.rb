require "active_record"
require "rails"

abort "Expected Ruby 3.4.13, got #{RUBY_VERSION}" unless RUBY_VERSION == "3.4.13"
abort "Expected Rails 8.1.4.1, got #{Rails.version}" unless Rails.version == "8.1.4.1"

if ENV["DATABASE_URL"]
  ActiveRecord::Base.establish_connection(ENV.fetch("DATABASE_URL"))
else
  require_relative "../../config/environment"
end
ActiveRecord::Base.connection_pool.with_connection do |connection|
  version = connection.select_value("SHOW server_version_num").to_i
  abort "Expected PostgreSQL 16 or later, got #{version}" if version < 160_000

  result = connection.select_value(%q(SELECT '{"ok":true}'::jsonb->>'ok'))
  abort "PostgreSQL JSONB round trip failed" unless result == "true"

  puts "Ruby #{RUBY_VERSION} and Rails #{Rails.version} connected to PostgreSQL #{version}"
end
