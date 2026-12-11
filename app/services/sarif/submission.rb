module Sarif
  class Submission
    def self.path(key)
      raise ArgumentError, "Invalid import key" unless Snapshot::UUID.match?(key)
      SourceImport::Storage.root.join("sarif", "#{key}.json")
    end

    def initialize(snapshot, upload, actor)
      @snapshot = snapshot
      @upload = upload
      @actor = actor
    end

    def call
      @snapshot.ensure_ready!
      unless @upload.is_a?(ActionDispatch::Http::UploadedFile) && @upload.size.positive?
        raise ApplicationError.new("SARIF_INVALID_SCHEMA", "SARIF ファイルを選択してください。")
      end
      if @upload.size > Validator::MAX_BYTES
        raise ApplicationError.new("SARIF_TOO_LARGE", "SARIF ファイルが上限を超えています。", status: :content_too_large)
      end

      key = SecureRandom.uuid
      @path = self.class.path(key)
      FileUtils.mkdir_p(@path.dirname, mode: 0o700)
      File.open(@path, File::WRONLY | File::CREAT | File::EXCL, 0o600) do |file|
        IO.copy_stream(@upload.tempfile, file, Validator::MAX_BYTES + 1)
        if file.size > Validator::MAX_BYTES
          raise ApplicationError.new("SARIF_TOO_LARGE", "SARIF ファイルが上限を超えています。", status: :content_too_large)
        end
      end

      @snapshot.with_lock do
        scan = @snapshot.scan_imports.create!(imported_by: @actor, filename: safe_filename,
          fingerprint: Digest::SHA256.file(@path).hexdigest, storage_key: key)
        ImportSarifJob.perform_later(scan.id)
        AuditEvent.record!("sarif.requested", scan, actor: @actor)
        scan
      end
    rescue StandardError
      FileUtils.rm_f(@path) if @path
      raise
    end

    private

    def safe_filename
      File.basename(@upload.original_filename.to_s.tr("\\", "/")).scrub.delete("\0").first(200)
    end
  end
end
