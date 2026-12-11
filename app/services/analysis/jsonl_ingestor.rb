module Analysis
  class JsonlIngestor
    PHASES = { "symbol" => 0, "reference" => 1, "diagnostic" => 2 }.freeze

    attr_reader :paths, :version, :digest

    def initialize(snapshot, source_dir, extracted_paths)
      @snapshot = snapshot
      @source_dir = Pathname.new(source_dir)
      @extracted = extracted_paths.to_set
      @paths = []
      @folders = {}
      @digest_builder = Digest::SHA256.new
      @counts = Hash.new(0)
      @languages = Hash.new(0)
    end

    def import!(path)
      Jsonl.each(path) { |record| consume(record) }
      Jsonl.invalid! unless @summary
      @digest = @digest_builder.hexdigest
      Jsonl.invalid! unless @summary["source_digest"] == @digest

      resolver = ReferenceResolver.new(@snapshot)
      resolver.resolve!(path)

      @summary.slice("file_count", "symbol_count", "reference_count", "diagnostic_count", "unsupported_count", "unsupported_paths").merge(
        "files_scanned" => @paths.size, "files_total" => @paths.size, "language_stats" => @languages,
        "unresolved_reference_count" => resolver.unresolved_count
      )
    end

    def partial?
      @has_errors
    end

    private

    def consume(record)
      Jsonl.invalid! if @summary

      type = record["type"]
      unless @version
        Jsonl.invalid! unless type == "meta" && record["protocol_version"] == 1 && record["analyzer_version"] == Jsonl::VERSION
        @version = record["analyzer_version"]
        return
      end

      case type
      when "file"
        flush_file
        start_file(record)
      when "summary"
        flush_file
        validate_summary(record)
        @summary = record
      when *PHASES.keys
        Jsonl.invalid! unless @file && PHASES.fetch(type) >= @phase
        @phase = PHASES.fetch(type)
        @counts[type] += 1
        public_send("collect_#{type}", record)
      else
        Jsonl.invalid!
      end
    end

    def start_file(record)
      path, language, sha, size, lines, loc, status = record.values_at("path", "language", "sha256", "bytes", "lines", "loc", "status")
      Jsonl.invalid! unless @extracted.include?(path) && (@paths.empty? || path > @paths.last)
      Jsonl.invalid! unless language.in?(SourceFile::LANGUAGES) && sha.is_a?(String) && Jsonl::SHA.match?(sha)
      Jsonl.invalid! unless Jsonl.integer?(size, 0, SourceImport::Limits.single_bytes) &&
        Jsonl.integer?(lines, 0, size) && Jsonl.integer?(loc, 0, lines) && status.in?(%w[parsed parse_error])
      Jsonl.invalid! if @paths.size >= SourceImport::Limits.file_count

      @file = record
      @phase = 0
      @symbols = []
      @diagnostics = []
      @file_key = Jsonl.key("file", path)
      @keys = { @file_key => true }
      @counts["file"] += 1
      @languages[language] += 1
      @paths << path
      @digest_builder.update("#{path}\0#{sha}\0")
      @has_errors ||= status == "parse_error"
    end

    public

    def collect_symbol(record)
      uid, parent, kind, name, qualified, start_line, end_line, ordinal =
        record.values_at("uid", "parent_uid", "kind", "name", "qualified_name", "start_line", "end_line", "ordinal")
      Jsonl.invalid! unless record["path"] == @file["path"] && record["language"] == @file["language"]
      Jsonl.invalid! unless kind.in?(CodeNode::KINDS - %w[file directory]) &&
        Jsonl.string?(name, 1024) && Jsonl.string?(qualified, 4096)
      Jsonl.invalid! unless Jsonl.integer?(start_line, 1, @file["lines"]) &&
        Jsonl.integer?(end_line, start_line, @file["lines"]) && Jsonl.integer?(ordinal, 1, @file["bytes"])
      expected = Jsonl.key("symbol", @file["language"], @file["path"], kind, qualified, ordinal)
      Jsonl.invalid! unless uid == expected && !@keys.key?(uid) && (parent.nil? || @keys.key?(parent))
      %w[start_column end_column].each do |key|
        Jsonl.invalid! unless Jsonl.integer?(record[key], 0, @file["bytes"])
      end

      @keys[uid] = true
      @symbols << record
    end

    def collect_reference(record)
      source, kind, raw, name, path, line = record.values_at("source_uid", "kind", "raw_target", "target_name", "target_path", "line")
      Jsonl.invalid! unless @keys.key?(source) && kind.in?(%w[imports inherits]) &&
        Jsonl.string?(raw, 4096) && Jsonl.integer?(line, 1, @file["lines"])
      Jsonl.invalid! if name && !Jsonl.string?(name, 4096)
      Jsonl.invalid! if path && !SourceImport::Path.valid?(path)
    end

    def collect_diagnostic(record)
      code, level, message, line, column = record.values_at("code", "level", "message", "line", "byte_column")
      Jsonl.invalid! unless record["path"] == @file["path"] && Jsonl.string?(code, 64) &&
        level.in?(%w[error warning info]) && Jsonl.string?(message, 4096) && Jsonl.integer?(line, 1, @file["lines"] + 1)
      Jsonl.invalid! if column && !Jsonl.integer?(column, 0, @file["bytes"])

      @diagnostics << { path: @file["path"], code:, level:, message:, line:, byte_column: column }
    end

    private

    def validate_summary(record)
      %w[file symbol reference diagnostic].each do |type|
        Jsonl.invalid! unless record["#{type}_count"] == @counts[type]
      end
      Jsonl.invalid! unless Jsonl.integer?(record["unsupported_count"], 0, @extracted.size - @paths.size)
      sample = record.fetch("unsupported_paths", [])
      Jsonl.invalid! unless sample.is_a?(Array) && sample.size <= [ 100, record["unsupported_count"] ].min &&
        sample.all? { |path| @extracted.include?(path) } && (sample & @paths).empty?
    end

    def flush_file
      return unless @file

      path, language, sha, size, lines, loc, status = @file.values_at("path", "language", "sha256", "bytes", "lines", "loc", "status")
      source = File.binread(@source_dir.join(path), size + 1).to_s
      Jsonl.invalid! unless source.bytesize == size && Digest::SHA256.hexdigest(source) == sha

      file = @snapshot.source_files.create!(path:, language:, sha256: sha, bytes: size, line_count: lines, loc:, parse_status: status)
      file_row = node_row(file.id, @file_key, "file", language, File.basename(path), path, lines.zero? ? nil : 1, lines.zero? ? nil : lines, { loc: }, sha)
      offsets = line_offsets(source)
      Jsonl.invalid! unless offsets.size - 1 == lines
      rows = [ file_row ] + @symbols.map { |record| symbol_row(file, record, source, offsets) }
      node_ids = CodeNode.insert_all!(rows, returning: %w[stable_key id]).rows.to_h

      directory = directory_node(File.dirname(path))
      edges = @symbols.map do |symbol|
        contains(node_ids.fetch(symbol["parent_uid"] || @file_key), node_ids.fetch(symbol["uid"]))
      end
      edges << contains(directory, node_ids.fetch(@file_key)) if directory
      CodeEdge.insert_all!(edges) if edges.any?
      diagnostics = @diagnostics.map { |diagnostic| diagnostic.merge(snapshot_id: @snapshot.id, source_file_id: file.id) }
      ParseDiagnostic.insert_all!(diagnostics) if diagnostics.any?
      @file = nil
    end

    def symbol_row(file, record, source, offsets)
      start_line, end_line = record.values_at("start_line", "end_line")
      first = offsets.fetch(start_line - 1)
      last = offsets.fetch(end_line)
      content_hash = Digest::SHA256.hexdigest(source.byteslice(first...last))
      metrics = { loc: end_line - start_line + 1, start_column: record["start_column"], end_column: record["end_column"] }
      node_row(file.id, record["uid"], record["kind"], file.language, record["name"], record["qualified_name"],
        start_line, end_line, metrics, content_hash)
    end

    def line_offsets(source)
      offsets = [ 0 ]
      source.each_line { |line| offsets << offsets.last + line.bytesize }
      offsets
    end

    def node_row(source_file_id, stable_key, kind, language, name, qualified_name, start_line, end_line, metrics, content_sha256)
      { snapshot_id: @snapshot.id, source_file_id:, stable_key:, kind:, language:, name:, qualified_name:,
        start_line:, end_line:, metrics:, content_sha256: }
    end

    def directory_node(path)
      return if path == "."
      return @folders[path] if @folders.key?(path)

      parent = directory_node(File.dirname(path))
      node = @snapshot.code_nodes.create!(stable_key: Jsonl.key("directory", path), kind: "directory",
        name: File.basename(path), qualified_name: path)
      CodeEdge.insert_all!([ contains(parent, node.id) ]) if parent
      @folders[path] = node.id
    end

    def contains(from, to)
      { snapshot_id: @snapshot.id, from_node_id: from, to_node_id: to, kind: "contains", confidence: "exact", details: {} }
    end
  end
end
