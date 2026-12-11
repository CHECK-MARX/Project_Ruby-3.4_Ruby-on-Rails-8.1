require "zip"
require "benchmark"

abort "Set BENCHMARK_DATABASE=isolated for a disposable database." unless ENV["BENCHMARK_DATABASE"] == "isolated"
admin = User.find_by!(email_address: ENV.fetch("TEST_ADMIN_EMAIL", "browser@example.test"))
project = Project.create!(name: "Performance fixture", slug: "perf-#{SecureRandom.hex(5)}",
  source_kind: "archive", source_locator: SecureRandom.uuid, created_by: admin)
archive = SourceImport::Storage.archive_path(project.source_locator)
FileUtils.mkdir_p(archive.dirname)
line_count = 0
Zip::OutputStream.open(archive) do |zip|
  500.times do |i|
    lines = [ "require_relative 'fixture#{(i + 1) % 500}'", "class Fixture#{i}" ]
    8.times do |number|
      lines << "  def method#{number}"
      10.times { |step| lines << "    value#{step} = #{i} + #{step}" }
      lines << "  end"
    end
    lines << "end"
    line_count += lines.size
    zip.put_next_entry("fixture#{i}.rb")
    zip.write(lines.join("\n") + "\n")
  end
end
snapshot = project.snapshots.create!(request_key: SecureRandom.uuid)
analysis_seconds = Benchmark.realtime { Analysis::SnapshotPipeline.new(snapshot).call }
snapshot.reload
abort "Analysis failed: #{snapshot.error_code}" unless snapshot.completed? && snapshot.source_files.count == 500

graph = project.snapshots.create!(request_key: SecureRandom.uuid, status: "completed", progress: 100, finished_at: Time.current)
files = (0...1_000).map do |i|
  { snapshot_id: graph.id, path: "perf#{i}.rb", language: "ruby", bytes: 1, line_count: 1, loc: 1,
    parse_status: "parsed", sha256: Analysis::Jsonl.key(i) }
end
file_ids = SourceFile.insert_all!(files, returning: %w[id path]).rows
nodes = file_ids.map do |id, path|
  { snapshot_id: graph.id, source_file_id: id, stable_key: Analysis::Jsonl.key("file", path), kind: "file",
    language: "ruby", name: path, qualified_name: path, metrics: { loc: 1 } }
end
ids = CodeNode.insert_all!(nodes, returning: %w[id]).rows.flatten
edges = ids.each_with_index.flat_map do |id, index|
  [ 1, 2 ].map do |step|
    { snapshot_id: graph.id, from_node_id: id, to_node_id: ids[(index + step) % ids.size],
      kind: "imports", confidence: "exact" }
  end
end
CodeEdge.insert_all!(edges)
extra = 9_000.times.map do |i|
  { snapshot_id: graph.id, source_file_id: file_ids[i % 1000].first,
    stable_key: Analysis::Jsonl.key("synthetic", i), kind: "function",
    language: "ruby", name: "symbol#{i}", qualified_name: "symbol#{i}" }
end
extra.each_slice(1_000) { |slice| CodeNode.insert_all!(slice) }
puts({ project_id: project.id, analysis_seconds: analysis_seconds.round(3), files: 500,
  lines: line_count, graph_snapshot_id: graph.id }.to_json)
abort "The 90-second analysis gate failed." if analysis_seconds > 90
