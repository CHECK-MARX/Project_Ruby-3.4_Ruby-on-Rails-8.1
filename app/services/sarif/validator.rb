require "json"
require "uri"
require "digest"

module Sarif
  class Validator
    MAX_BYTES = 25 * 1024 * 1024
    MAX_FINDINGS = 50_000
    LEVELS = { "error" => "high", "warning" => "medium", "note" => "low", "none" => "info" }.freeze

    attr_reader :providers

    def initialize(filename)
      bytes = File.binread(filename, MAX_BYTES + 1).to_s.force_encoding(Encoding::UTF_8)
      invalid! unless bytes.valid_encoding? && bytes.bytesize <= MAX_BYTES
      document = JSON.parse(bytes.delete_prefix("\uFEFF"), max_nesting: 64)
      invalid! unless document.is_a?(Hash) && document["version"] == "2.1.0" && document["runs"].is_a?(Array)
      @runs = document["runs"]
      @providers = []
    rescue JSON::ParserError, SystemCallError
      invalid!
    end

    def each
      count = 0
      @runs.each do |run|
        invalid! unless run.is_a?(Hash)
        driver = run.dig("tool", "driver")
        invalid! unless driver.is_a?(Hash)
        provider = bounded_text(driver["name"], 200)
        @providers << provider unless @providers.include?(provider)
        results = run.fetch("results", [])
        invalid! unless results.is_a?(Array)
        results.each do |result|
          count += 1
          invalid! if count > MAX_FINDINGS || !result.is_a?(Hash)
          yield attributes(provider, result, driver, run)
        end
      end
    rescue TypeError, NoMethodError
      invalid!
    end

    private

    def attributes(provider, result, driver, run)
      rule_id = result["ruleId"]
      index = result["ruleIndex"]
      rule_id ||= driver.fetch("rules", [])[index]&.fetch("id", nil) if index.is_a?(Integer) && index >= 0
      rule = bounded_text(rule_id, 512)
      message = bounded_text(result.dig("message", "text") || result.dig("message", "markdown"), 8_192)
      physical = Array(result["locations"]).first&.fetch("physicalLocation", nil)
      location = physical&.fetch("artifactLocation", nil)
      if location && location["uri"].blank? && location["index"].is_a?(Integer) && location["index"] >= 0
        location = run.fetch("artifacts", [])[location["index"]]&.fetch("location", nil)
      end
      raw_uri = location&.fetch("uri", nil)
      path = normalize_uri(raw_uri, location&.fetch("uriBaseId", nil))
      start_line = physical&.dig("region", "startLine")
      line = start_line if start_line.is_a?(Integer) && start_line.between?(1, 2_147_483_647)
      original = result.dig("properties", "severity")
      level = result["level"]
      normalized = original.to_s.downcase
      severity = normalized.in?(Finding::SEVERITIES) ? normalized : LEVELS.fetch(level, "unknown")
      value = original.presence || level
      {
        provider:, rule_id: rule, message:, path:, line:, severity:,
        original_severity: value.is_a?(String) ? value.first(120) : nil,
        fingerprint: fingerprint(result, provider, rule, raw_uri, line, message)
      }
    end

    def fingerprint(result, provider, rule, uri, line, message)
      values = result["fingerprints"]
      if values.is_a?(Hash) && values.any? && values.values.all?(String)
        return Digest::SHA256.hexdigest(JSON.generate([ provider, rule, values.sort.to_h ]))
      end

      Digest::SHA256.hexdigest(JSON.generate([ provider, rule, uri, line, message ]))
    end

    def normalize_uri(uri, base)
      return unless uri.is_a?(String) && uri.bytesize <= 4_096
      return unless base.nil? || base.in?(%w[SRCROOT %SRCROOT%])
      return if uri.match?(/\A[a-z][a-z0-9+.-]*:|[?#]|%(?![0-9a-f]{2})/i)

      decoded = URI::DEFAULT_PARSER.unescape(uri).force_encoding(Encoding::UTF_8)
      decoded = decoded.delete_prefix("./") while decoded.start_with?("./")
      decoded.unicode_normalize if SourceImport::Path.valid?(decoded)
    end

    def bounded_text(value, limit)
      invalid! unless value.is_a?(String) && value.present? && !value.include?("\0")
      value.first(limit)
    end

    def invalid!
      raise ApplicationError.new("SARIF_INVALID_SCHEMA", "SARIF 2.1.0 の形式または結果件数を確認してください。")
    end
  end
end
