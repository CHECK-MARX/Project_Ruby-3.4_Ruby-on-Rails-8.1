module Git
  class ArchiveReader
    def initialize(source, revision, destination)
      @source = source
      @revision = revision
      @writer = SourceImport::TreeWriter.new(destination)
    end

    def extract!
      extracted = LocalRepository.open(@source) do |repository|
        repository.verify_commit!(@revision)
        listing = repository.capture("ls-tree", "-r", "-l", "-z", "--full-tree", @revision, "--", limit: 48 * 1024 * 1024)
        repository.blobs do |input, output|
          listing.each_line("\0") do |entry|
            line, path = entry.delete_suffix("\0").split("\t", 2)
            mode, type, oid, size = line.split
            LocalRepository.invalid! unless mode.in?(%w[100644 100755]) && type == "blob" &&
              Snapshot::COMMIT.match?(oid.to_s) && size&.match?(/\A\d+\z/) && path
            bytes = size.to_i
            @writer.write(path, bytes) do |file|
              input.puts(oid)
              header = output.gets(1024)
              LocalRepository.invalid! unless header == "#{oid} blob #{bytes}\n"
              IO.copy_stream(output, file, bytes)
              LocalRepository.invalid! unless output.read(1) == "\n"
            end
          end
        end
        @writer.paths
      end
      extracted || LocalRepository.invalid!
    end
  end
end
