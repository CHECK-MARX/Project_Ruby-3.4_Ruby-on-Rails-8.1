module SourceImport
  module WindowsFolders
    PREFIX = ".code-universe-windows/".freeze
    ID = /\A[0-9a-f]{32}\z/

    Entry = Data.define(:id, :name, :directory) do
      def relative_path = "#{PREFIX}#{id}"
    end

    module_function

    def choices
      configured.filter_map { |id, name| entry(id, name) }.sort_by(&:name)
    end

    def find(id)
      return unless id.is_a?(String) && ID.match?(id)

      entry(id, configured[id])
    end

    def find!(id)
      find(id) || raise(ApplicationError.new("WINDOWS_FOLDER_UNAVAILABLE", "Windows で接続したフォルダーを選んでください。"))
    end

    def configured
      definitions = JSON.parse(ENV.fetch("CODE_UNIVERSE_WINDOWS_FOLDERS", "{}"))
      definitions.is_a?(Hash) ? definitions : {}
    rescue JSON::ParserError
      {}
    end

    def entry(id, name)
      return unless ID.match?(id) && name.is_a?(String) && name.present? && name.length <= 120

      root = Pathname.new(ENV.fetch("CODE_UNIVERSE_WINDOWS_FOLDER_ROOT", "/code-universe-windows"))
      directory = root.join(id)
      Entry.new(id, name, directory) if directory.realpath == directory && directory.directory?
    rescue SystemCallError
      nil
    end
  end
end
