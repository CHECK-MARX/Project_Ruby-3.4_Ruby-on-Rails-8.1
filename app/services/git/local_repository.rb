require "find"
require "tempfile"
require "timeout"
require "open3"

module Git
  class LocalRepository
    attr_reader :head

    def self.open(source)
      root = SourceImport::Mount.resolve!(source)
      gitdir = root.join(".git")
      return unless gitdir.exist? || gitdir.symlink?
      invalid! unless gitdir.realpath == gitdir && gitdir.directory?

      Dir.mktmpdir("code-universe-git-") do |workspace|
        yield new(gitdir, Pathname.new(workspace))
      end
    rescue SystemCallError, Timeout::Error
      invalid!
    end

    def self.invalid!
      raise ApplicationError.new("INVALID_GIT_SOURCE", "ローカル Git の履歴を読み取れませんでした。")
    end

    def initialize(gitdir, workspace)
      @gitdir = gitdir
      @head = read_head
      @objects = gitdir.join("objects")
      verify_objects
      setup_gitdir(workspace)
      @workspace = workspace
    end

    def capture(*args, limit: 2 * 1024 * 1024)
      Tempfile.create("git-output", binmode: true) do |output|
        pid = Process.spawn(environment, *command(*args), out: output, err: File::NULL, in: File::NULL,
          pgroup: true, unsetenv_others: true, rlimit_fsize: limit)
        begin
          status = Timeout.timeout(20) { Process.waitpid2(pid).last }
          self.class.invalid! unless status.success?
          output.rewind
          output.read
        ensure
          stop_process(pid) unless status
        end
      end
    end

    def verify_commit!(revision)
      self.class.invalid! unless Snapshot::COMMIT.match?(revision.to_s) && revision.size == @head.size
      actual = capture("rev-parse", "--verify", "#{revision}^{commit}").strip
      self.class.invalid! unless actual == revision
    end

    def blobs
      Open3.popen2(environment, *command("cat-file", "--batch"), err: File::NULL,
        pgroup: true, unsetenv_others: true) do |input, output, child|
        input.binmode
        output.binmode
        begin
          Timeout.timeout(120) { yield input, output }
          input.close
          self.class.invalid! unless child.value.success?
        ensure
          stop_child(child) if child.alive?
        end
      end
    end

    private

    def command(*args)
      [ "git", "--git-dir=#{@workspace}", "--no-optional-locks", "-c", "core.hooksPath=/dev/null", *args ]
    end

    def environment
      { "PATH" => ENV.fetch("PATH"), "LANG" => "C.UTF-8", "GIT_CONFIG_NOSYSTEM" => "1",
        "GIT_CONFIG_GLOBAL" => "/dev/null", "GIT_TERMINAL_PROMPT" => "0", "GIT_ALLOW_PROTOCOL" => "",
        "GIT_NO_LAZY_FETCH" => "1", "GIT_NO_REPLACE_OBJECTS" => "1",
        "GIT_OBJECT_DIRECTORY" => @objects.to_s }
    end

    def read_head
      text = read_metadata("HEAD", 1024).strip
      if text.start_with?("ref: ")
        ref = text.delete_prefix("ref: ")
        self.class.invalid! unless ref.start_with?("refs/") && SourceImport::Path.valid?(ref)
        text = read_metadata(ref, 1024, optional: true)&.strip
        unless text
          prefix = read_metadata("packed-refs", 4 * 1024 * 1024, optional: true)
          entry = prefix&.each_line&.find { |line| line.strip.split(" ", 2).last == ref }
          text = entry&.split(" ", 2)&.first
        end
      end
      self.class.invalid! unless Snapshot::COMMIT.match?(text.to_s)
      text
    end

    def read_metadata(relative, limit, optional: false)
      file = @gitdir.join(relative)
      return if optional && !file.exist? && !file.symlink?
      self.class.invalid! unless file.realpath == file && file.file? && file.stat.nlink == 1

      content = File.binread(file, limit + 1).to_s.force_encoding(Encoding::UTF_8)
      self.class.invalid! unless content.valid_encoding? && content.bytesize <= limit
      content
    end

    def verify_objects
      self.class.invalid! unless @objects.realpath == @objects && @objects.directory?
      count = 0
      Find.find(@objects.to_s) do |location|
        relative = location.delete_prefix("#{@objects}/")
        stat = File.lstat(location)
        if relative.in?(%w[info/alternates info/http-alternates]) || relative.end_with?(".promisor")
          self.class.invalid!
        end
        self.class.invalid! unless stat.directory? || (stat.file? && stat.nlink == 1)
        count += 1
        self.class.invalid! if count > 250_000
      end
    end

    def setup_gitdir(dir)
      FileUtils.mkdir_p(dir.join("refs"))
      FileUtils.mkdir_p(dir.join("objects"))
      File.write(dir.join("HEAD"), "#{@head}\n")
      config = "[core]\n\tbare = true\n\tcommitGraph = false\n\trepositoryformatversion = #{@head.size == 64 ? 1 : 0}\n"
      config += "[extensions]\n\tobjectformat = sha256\n" if @head.size == 64
      File.write(dir.join("config"), config)
    end

    def stop_child(child)
      Process.kill("KILL", -child.pid)
    rescue Errno::ESRCH
      nil
    end

    def stop_process(pid)
      Process.kill("KILL", -pid)
      Process.waitpid(pid)
    rescue Errno::ESRCH, Errno::ECHILD
      nil
    end
  end
end
