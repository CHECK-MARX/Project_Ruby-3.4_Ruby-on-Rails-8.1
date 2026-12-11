module SourceImport
  class Removal
    def self.transaction
      parent = Storage.root.join("work")
      FileUtils.mkdir_p(parent, mode: 0o700)
      Dir.mktmpdir("retire-", parent) do |temporary|
        removal = new(temporary)
        begin
          yield removal
        rescue StandardError
          removal.restore
          raise
        end
      end
    end

    def initialize(temporary)
      @temporary = temporary
      @moves = []
    end

    def remove(path)
      return unless File.exist?(path)

      backup = File.join(@temporary, @moves.size.to_s)
      File.rename(path, backup)
      @moves << [ path, backup ]
    end

    def restore
      @moves.reverse_each { |path, backup| File.rename(backup, path) }
    end
  end
end
