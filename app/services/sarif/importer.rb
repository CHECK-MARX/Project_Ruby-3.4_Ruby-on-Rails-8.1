module Sarif
  class Importer
    def initialize(scan)
      @scan = scan
      @path = Submission.path(scan.storage_key)
      @snapshot = scan.snapshot
      @matcher = Matcher.new(@snapshot)
    end

    def call
      validator = Validator.new(@path)
      @scan.with_lock do
        rows = []
        validator.each do |attributes|
          match = @matcher.match(attributes[:path], attributes[:line])
          rows << { snapshot_id: @snapshot.id, scan_import_id: @scan.id, code_node_id: nil,
            source_file_id: nil, **attributes, **match }
          flush(rows) if rows.size >= 1_000
        end
        flush(rows)
        @scan.update!(status: "completed", provider: validator.providers.join(", ").first(240))
        AuditEvent.record!("sarif.completed", @scan, actor: @scan.imported_by)
      end
    rescue ApplicationError => error
      fail_import(error.code)
    rescue StandardError => error
      Rails.logger.error("scan_import_id=#{@scan.id} exception=#{error.class.name}")
      fail_import("SARIF_IMPORT_FAILED")
    ensure
      FileUtils.rm_f(@path)
    end

    private

    def flush(rows)
      return if rows.empty?

      Finding.insert_all(rows, unique_by: %i[scan_import_id fingerprint])
      rows.clear
    end

    def fail_import(code)
      @scan.update!(status: "failed", error_code: code)
      AuditEvent.record!("sarif.failed", @scan, actor: @scan.imported_by, payload: { error_code: code })
    end
  end
end
