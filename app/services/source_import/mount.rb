module SourceImport
  module Mount
    module_function

    def resolve!(source)
      relative_path = source&.relative_path
      if relative_path&.start_with?(WindowsFolders::PREFIX)
        return WindowsFolders.find(relative_path.delete_prefix(WindowsFolders::PREFIX))&.directory || invalid!
      end

      resolve_path!(root!, relative_path)
    rescue SystemCallError
      invalid!
    end

    def directories(relative_path)
      root = root!
      directory = relative_path.nil? ? root : resolve_path!(root, relative_path)
      directory.each_child.filter_map do |child|
        name = child.basename.to_s
        path = relative_path.nil? ? name : "#{relative_path}/#{name}"
        [ name, path ] if Path.valid?(path) && child.lstat.directory?
      rescue Errno::ENOENT, Errno::EACCES
        nil
      end.sort_by(&:first)
    rescue SystemCallError
      invalid!
    end

    def root!
      base = ENV["CODE_UNIVERSE_REPO_ROOT"]
      invalid! if base.blank?

      Pathname.new(base).realpath
    end

    def resolve_path!(root, relative_path)
      invalid! unless Path.valid?(relative_path)

      directory = root.join(relative_path)
      resolved = directory.realpath
      invalid! unless resolved == directory && resolved.to_s.start_with?("#{root}/") && resolved.directory?
      resolved
    end

    def invalid!
      raise ApplicationError.new("SOURCE_OUTSIDE_ALLOWLIST", "登録済みの読み取り専用ソースを確認してください。")
    end
  end
end
