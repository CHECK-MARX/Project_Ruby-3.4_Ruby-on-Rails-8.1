require "zip"
require "zlib"

module SourceImport
  class Archive
    MAX_ENTRIES = 30_000
    MAX_RATIO = 200
    CHUNK_BYTES = 64 * 1024

    def initialize(archive_path, root)
      @archive_path = archive_path
      @root = Pathname.new(root)
      @written = 0
    end

    def extract!
      count = File.open(@archive_path, "rb") { |io| Zip::CentralDirectory.new.count_entries(io) }
      raise too_large if count > MAX_ENTRIES || File.size(@archive_path) > Limits.archive_bytes

      Zip::File.open(@archive_path) do |zip|
        invalid_archive! if zip.size != count
        plan = extraction_plan(zip.entries)
        plan.filter_map do |entry, path|
          if entry.directory?
            verify_entry!(entry, nil)
            next
          end
          if Path.excluded?(path)
            verify_entry!(entry, nil)
            next
          end

          destination = @root.join(path)
          FileUtils.mkdir_p(destination.dirname, mode: 0o700)
          File.open(destination, File::WRONLY | File::CREAT | File::EXCL, 0o600) do |output|
            verify_entry!(entry, output)
          end
          path
        end
      end
    rescue Zip::Error, Zlib::Error, EOFError, EncodingError, Errno::ENOENT
      invalid_archive!
    end

    private

    def extraction_plan(entries)
      seen = {}
      total = 0
      source_count = 0
      entries.map do |entry|
        path = entry.name.dup.force_encoding(Encoding::UTF_8)
        path = path.delete_suffix("/") if entry.directory?
        invalid_path! unless Path.valid?(path) && regular_type?(entry)
        path = path.unicode_normalize
        invalid_path! if seen.key?(path)
        seen[path] = entry.directory?
        total += entry.size
        raise too_large if total > Limits.total_bytes || entry.size > [ entry.compressed_size, 1 ].max * MAX_RATIO

        if !entry.directory? && Path.source_extension?(path) && !Path.excluded?(path)
          source_count += 1
          raise too_large if entry.size > Limits.single_bytes || source_count > Limits.file_count
        end
        [ entry, path ]
      end.tap do |plan|
        plan.each do |_entry, path|
          parts = path.split("/")
          while parts.length > 1
            parts.pop
            invalid_path! if seen[parts.join("/")] == false
          end
        end
      end
    end

    def regular_type?(entry)
      return false if entry.symlink? || (entry.gp_flags & 1) != 0

      mode = (entry.external_file_attributes >> 16) & 0o170000
      expected = entry.directory? ? 0o040000 : 0o100000
      mode.zero? || mode == expected
    end

    def verify_entry!(entry, output)
      if entry.directory?
        invalid_archive! unless entry.size.zero?
        return
      end

      size = 0
      crc = 0
      entry.get_input_stream do |input|
        while (chunk = input.read(CHUNK_BYTES)) && !chunk.empty?
          size += chunk.bytesize
          @written += chunk.bytesize
          raise too_large if @written > Limits.total_bytes
          invalid_archive! if size > entry.size
          crc = Zlib.crc32(chunk, crc)
          output&.write(chunk)
        end
      end
      invalid_archive! unless size == entry.size && crc == entry.crc
    end

    def invalid_path!
      raise ApplicationError.new("INVALID_ARCHIVE_PATH", "ZIPに安全でないパスまたはファイル種別が含まれています。")
    end

    def invalid_archive!
      raise ApplicationError.new("INVALID_ARCHIVE", "ZIPの構造またはチェックサムが不正です。")
    end

    def too_large
      ApplicationError.new("ARCHIVE_TOO_LARGE", "ZIPの展開上限を超えています。", status: :content_too_large)
    end
  end
end
