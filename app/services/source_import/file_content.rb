module SourceImport
  class FileContent
    MAX_LINES = 200
    MAX_LINE_BYTES = 8 * 1024

    def initialize(file, first, last)
      @file = file
      @first = [ first.to_i, 1 ].max
      requested_last = last.present? ? [ last.to_i, @first ].max : @first + 39
      @last = [ requested_last, @first + MAX_LINES - 1, file.line_count ].min
    end

    def call
      result = []
      if @first <= @last
        File.open(safe_location, "rb") do |stream|
          stream.each_line.with_index(1) do |line, number|
            break if number > @last
            next if number < @first

            text = line.delete_suffix("\n").delete_suffix("\r").byteslice(0, MAX_LINE_BYTES).force_encoding(Encoding::UTF_8).scrub
            result << { number:, text: }
          end
        end
      end
      { path: @file.path, start_line: @first, end_line: @last, lines: result, line_count: @file.line_count }
    rescue SystemCallError
      raise ApplicationError.new("SOURCE_NOT_FOUND", "保存されたソースを読み取れませんでした。", status: :not_found)
    end

    private

    def safe_location
      root = Storage.snapshot_path(@file.snapshot).realpath
      raise Errno::ENOENT unless Path.valid?(@file.path)

      location = root.join(@file.path)
      real = location.realpath
      raise Errno::ENOENT unless real == location && real.to_s.start_with?("#{root}/") && real.file?

      real
    end
  end
end
