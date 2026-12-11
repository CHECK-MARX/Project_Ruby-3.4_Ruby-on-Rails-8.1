module SourceImport
  module Limits
    module_function

    def archive_bytes = positive("CODE_UNIVERSE_ARCHIVE_LIMIT", 100 * 1024 * 1024)
    def total_bytes = positive("CODE_UNIVERSE_TOTAL_SOURCE_LIMIT", 500 * 1024 * 1024)
    def single_bytes = positive("CODE_UNIVERSE_SINGLE_FILE_LIMIT", 2 * 1024 * 1024)
    def file_count = positive("CODE_UNIVERSE_FILE_LIMIT", 20_000)
    def analyzer_seconds = positive("CODE_UNIVERSE_ANALYZER_TIMEOUT", 120)
    def graph_nodes = [ positive("CODE_UNIVERSE_GRAPH_NODE_LIMIT", 3_000), 3_000 ].min

    def positive(key, default)
      value = Integer(ENV.fetch(key, default), exception: false)
      raise ArgumentError, "#{key} must be a positive integer" unless value&.positive?

      value
    end
  end
end
