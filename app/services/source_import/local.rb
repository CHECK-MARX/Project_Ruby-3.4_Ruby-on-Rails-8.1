require "find"

module SourceImport
  class Local
    def initialize(source, destination)
      @root = Mount.resolve!(source)
      @writer = TreeWriter.new(destination)
    end

    def extract!
      Find.find(@root.to_s) do |location|
        next if location == @root.to_s

        path = location.delete_prefix("#{@root}/")
        Mount.invalid! unless Path.valid?(path)
        stat = File.lstat(location)
        if stat.directory?
          Find.prune if Path.excluded?("#{path}/entry")
          next
        end
        Mount.invalid! unless stat.file? && stat.nlink == 1
        @writer.write(path, stat.size) { |output| copy(location, stat, output) }
      end
      @writer.paths
    rescue SystemCallError
      Mount.invalid!
    end

    private

    def copy(location, stat, output)
      resolved = File.realpath(location)
      Mount.invalid! unless resolved == location
      File.open(location, "rb") do |input|
        opened = input.stat
        Mount.invalid! unless opened.ino == stat.ino && opened.dev == stat.dev && opened.nlink == 1
        IO.copy_stream(input, output, stat.size + 1)
        Mount.invalid! unless input.stat.mtime == stat.mtime && input.stat.ctime == stat.ctime
      end
    end
  end
end
