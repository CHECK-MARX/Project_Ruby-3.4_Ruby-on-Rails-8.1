require "json"
require "digest"

module Analysis
  module Jsonl
    MAX_LINE = 256 * 1024
    SHA = /\A[0-9a-f]{64}\z/
    VERSION = "1.0.0"
    module_function

    def key(*values)
      Digest::SHA256.hexdigest(values.join("\0"))
    end

    def each(path)
      invalid! if File.size(path) > Runner::MAX_OUTPUT

      File.open(path, "rb") do |file|
        file.each_line(MAX_LINE + 1) do |line|
          invalid! unless line.bytesize <= MAX_LINE && line.end_with?("\n")
          invalid! unless line.force_encoding(Encoding::UTF_8).valid_encoding?

          record = JSON.parse(line, max_nesting: 10)
          invalid! unless record.is_a?(Hash)
          yield record
        end
      end
    rescue JSON::ParserError
      invalid!
    end

    def invalid!
      raise ApplicationError.new("INVALID_ANALYSIS_OUTPUT", "解析結果が出力契約に適合しませんでした。")
    end

    def string?(value, limit)
      value.is_a?(String) && value.bytesize.between?(1, limit) && !value.include?("\0")
    end

    def integer?(value, min, max)
      value.is_a?(Integer) && value.between?(min, max)
    end
  end
end
