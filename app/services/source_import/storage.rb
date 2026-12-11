require "fileutils"
require "tmpdir"

module SourceImport
  module Storage
    module_function

    def root
      Rails.root.join(ENV.fetch("CODE_UNIVERSE_STORAGE_ROOT", "storage"))
    end

    def archive_path(locator)
      raise ArgumentError, "Invalid archive locator" unless Snapshot::UUID.match?(locator)

      root.join("archives", "#{locator}.zip")
    end

    def snapshot_path(snapshot)
      root.join("snapshots", snapshot.project_id.to_s, snapshot.id.to_s)
    end

    def remove_snapshot(snapshot)
      FileUtils.rm_rf(snapshot_path(snapshot))
    end

    def publish_snapshot(source, snapshot)
      target = snapshot_path(snapshot)
      FileUtils.mkdir_p(target.dirname, mode: 0o700)
      raise ApplicationError.new("INVALID_SOURCE", "保存先を確保できませんでした。") if target.exist?

      File.rename(source, target)
    end

    def with_workspace(snapshot, &block)
      parent = root.join("work")
      FileUtils.mkdir_p(parent, mode: 0o700)
      Dir.mktmpdir("snapshot-#{snapshot.id}-", parent, &block)
    end

    def save_archive(upload, locator)
      unless upload.is_a?(ActionDispatch::Http::UploadedFile) && upload.size.positive?
        raise ApplicationError.new("INVALID_ARCHIVE", "ZIPファイルを選択してください。")
      end

      limit = Limits.archive_bytes
      raise archive_size_error if upload.size > limit

      destination = archive_path(locator)
      FileUtils.mkdir_p(destination.dirname, mode: 0o700)
      File.open(destination, File::WRONLY | File::CREAT | File::EXCL, 0o600) do |file|
        IO.copy_stream(upload.tempfile, file, limit + 1)
        raise archive_size_error if file.size > limit
      end
    end

    def archive_size_error
      ApplicationError.new("ARCHIVE_TOO_LARGE", "ZIPファイルがアップロード上限を超えています。", status: :content_too_large)
    end
  end
end
