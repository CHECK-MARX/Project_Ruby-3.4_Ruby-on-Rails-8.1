require "json"

module Analysis
  class Runner
    MAX_OUTPUT = 200 * 1024 * 1024
    COMMAND = "import runpy,sys;sys.path.insert(0,sys.argv.pop(1));runpy.run_module('code_universe_analyzer.cli',run_name='__main__')"

    def initialize(snapshot, source, workspace)
      @snapshot = snapshot
      @source = source
      @stdout = File.join(workspace, "analysis.jsonl")
      @stderr = File.join(workspace, "progress.jsonl")
    end

    def run
      File.open(@stdout, "wb", 0o600) do |stdout|
        File.open(@stderr, "wb", 0o600) do |stderr|
          pid = Process.spawn({ "PATH" => ENV.fetch("PATH"), "LANG" => "C.UTF-8" }, *command,
            unsetenv_others: true, in: File::NULL, out: stdout, err: stderr, chdir: Rails.root,
            pgroup: true, rlimit_fsize: MAX_OUTPUT, rlimit_as: 512 * 1024 * 1024)
          wait_for(pid)
        end
      end
      @stdout
    rescue Errno::ENOENT
      raise ApplicationError.new("PARSER_CRASH", "解析環境を起動できませんでした。")
    end

    private

    def command
      [
        analyzer_python, "-I", "-B", "-c", COMMAND,
        Rails.root.join("analyzer", "src").to_s, @source.to_s,
        "--file-limit", SourceImport::Limits.file_count.to_s,
        "--single-file-limit", SourceImport::Limits.single_bytes.to_s,
        "--total-source-limit", SourceImport::Limits.total_bytes.to_s,
        "--overrides", JSON.generate(@snapshot.project.language_overrides)
      ]
    end

    def analyzer_python
      local = Rails.root.join("analyzer", ".venv", "bin", "python")
      ENV.fetch("CODE_UNIVERSE_PYTHON") { local.executable? ? local.to_s : "python3.12" }
    end

    def wait_for(pid)
      deadline = monotonic + SourceImport::Limits.analyzer_seconds
      last_report = 0
      status = nil
      loop do
        status = Process.waitpid2(pid, Process::WNOHANG)&.last
        break if status

        now = monotonic
        if now >= deadline
          raise ApplicationError.new("ANALYZER_TIMEOUT", "解析時間の上限を超えました。")
        end

        if now - last_report >= 1
          report_progress
          last_report = now
        end
        sleep 0.05
      end

      return if status.success?

      raise ApplicationError.new("PARSER_CRASH", "解析プロセスが途中で終了しました。")
    ensure
      unless status
        begin
          Process.kill("KILL", -pid)
        rescue Errno::ESRCH
          nil
        ensure
          Process.waitpid(pid)
        end
      end
    end

    def report_progress
      size = File.size(@stderr)
      return if size.zero?

      bytes = File.binread(@stderr, [ 8192, size ].min, [ size - 8192, 0 ].max)
      line = bytes.split("\n").last
      return unless line&.start_with?("{")

      entry = JSON.parse(line)
      scanned, total, path = entry.values_at("files_scanned", "files_total", "current_file")
      return unless total.is_a?(Integer) && total.positive? && scanned.is_a?(Integer) && scanned.between?(0, total)
      return unless SourceImport::Path.valid?(path)

      progress = [ @snapshot.progress, 15 + (65 * scanned / total) ].max
      @snapshot.update!(progress:, stats: { "files_scanned" => scanned, "files_total" => total, "current_file" => path })
    rescue JSON::ParserError
      nil
    end

    def monotonic
      Process.clock_gettime(Process::CLOCK_MONOTONIC)
    end
  end
end
