module SourceImport
  class TreeWriter
    attr_reader :paths

    def initialize(destination)
      @destination = Pathname.new(destination)
      @paths = []
      @written = 0
      @supported = 0
      @seen = Set.new
    end

    def write(raw, size)
      path = raw.dup.force_encoding(Encoding::UTF_8)
      Mount.invalid! unless Path.valid?(path)
      path = path.unicode_normalize
      Mount.invalid! unless @seen.add?(path)
      quota! if @seen.size > Archive::MAX_ENTRIES
      return if Path.excluded?(path)

      if Path.source_extension?(path)
        @supported += 1
        quota! if @supported > Limits.file_count || size > Limits.single_bytes
      end
      @written += size
      quota! if @written > Limits.total_bytes

      destination = @destination.join(path)
      FileUtils.mkdir_p(destination.dirname, mode: 0o700)
      File.open(destination, File::WRONLY | File::CREAT | File::EXCL, 0o600) do |file|
        yield file
        Mount.invalid! unless file.size == size
      end
      @paths << path
    end

    private

    def quota!
      raise ApplicationError.new("SOURCE_TOO_LARGE", "ソースが取り込み上限を超えています。", status: :content_too_large)
    end
  end
end
