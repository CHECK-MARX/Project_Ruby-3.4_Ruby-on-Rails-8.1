require "test_helper"
require "zip"

class AnalysisWorkflowTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper

  setup do
    admin = User.create!(email_address: "analyst@example.test", password: "analysis-password", role: :admin)
    post session_path, params: { email_address: admin.email_address, password: "analysis-password" }
  end

  teardown do
    if @project
      @project.snapshots.each { |snapshot| SourceImport::Storage.remove_snapshot(snapshot) }
      FileUtils.rm_f(SourceImport::Storage.archive_path(@project.source_locator))
    end
  end

  test "ZIP is analyzed by the Python worker and returned as an exact graph" do
    create_project({
      "model.rb" => "class Model\n  def active? = true\nend\n",
      "services/Service.java" => "package services; class Service { void run() {} }\n"
    })
    snapshot = analyze
    assert_equal "completed", snapshot.status, snapshot.error_code
    assert_equal 2, snapshot.source_files.count
    assert_equal %w[Model Service active? run], snapshot.code_nodes.where(kind: %w[class method]).pluck(:name).sort

    get graph_api_v1_snapshot_path(snapshot), params: { level: "symbol" }
    assert_response :success
    data = response.parsed_body.fetch("data")
    ids = data.fetch("nodes").pluck("id")
    assert_includes data.fetch("nodes").pluck("label"), "active?"
    assert data.fetch("links").all? { |link| ids.include?(link["source"]) && ids.include?(link["target"]) }
  end

  test "a broken file is diagnosed and ambiguous Java imports never create graph edges" do
    create_project({
      "one/User.java" => "package models; class User {}\n",
      "two/User.java" => "package models; class User {}\n",
      "app/App.java" => "import models.User; class App {}\n",
      "broken.rb" => "class (\n",
      "valid.py" => "def good():\n    return 1\n"
    })
    snapshot = analyze
    assert_equal "partial", snapshot.status, snapshot.error_code
    assert snapshot.source_files.find_by!(path: "broken.rb").parse_error?
    assert snapshot.parse_diagnostics.exists?(code: "PARSER_ERROR")
    assert snapshot.code_nodes.exists?(name: "good", kind: "function")
    assert_equal [ "ambiguous" ], snapshot.unresolved_references.where(raw_target: "models.User").pluck(:reason)
    assert_empty snapshot.code_edges.where(kind: "imports")

    repeated = analyze(force: true)
    assert_equal snapshot.source_digest, repeated.source_digest
    assert_equal snapshot.code_nodes.order(:stable_key).pluck(:stable_key),
      repeated.code_nodes.order(:stable_key).pluck(:stable_key)
  end

  test "Rust files enter the universe with exact module and trait edges and readable source" do
    create_project({
      "src/lib.rs" => "mod worker;\nmod ambiguous;\nstruct Point;\ntrait Measure {}\nimpl Measure for Point {}\n",
      "src/worker.rs" => "pub fn run() {}\n",
      "src/ambiguous.rs" => "pub struct First;\n",
      "src/ambiguous/mod.rs" => "pub struct Second;\n"
    })
    snapshot = analyze
    assert snapshot.completed?, snapshot.error_code
    assert_equal 4, snapshot.stats.dig("language_stats", "rust")
    assert_equal 0, snapshot.stats.fetch("unsupported_count")
    assert_equal [ "ambiguous" ], snapshot.unresolved_references.where(raw_target: "mod ambiguous").pluck(:reason)
    assert_equal "src/worker.rs", snapshot.code_edges.find_by!(kind: "imports").to_node.qualified_name
    implementation = snapshot.code_edges.find_by!(kind: "inherits")
    assert_equal [ "Point", "Measure", "exact" ], [ implementation.from_node.name, implementation.to_node.name, implementation.confidence ]

    get universe_snapshot_path(snapshot)
    assert_response :success
    assert_select "select#universe-language option[value=rust]", text: "Rust"
    get file_content_api_v1_snapshot_path(snapshot, file_id: snapshot.source_files.find_by!(path: "src/worker.rs").id)
    assert_response :success
    assert_equal "pub fn run() {}", response.parsed_body.dig("data", "lines", 0, "text")
  end

  test "analyzer never evaluates source and another request reuses an identical archive" do
    Dir.mktmpdir("static-only") do |directory|
      marker = File.join(directory, "execution-marker")
      create_project({ "sample.rb" => "File.write(#{marker.inspect}, 'fixture')\nclass Sample; end\n" })
      snapshot = analyze
      assert snapshot.completed?, snapshot.error_code
      assert_not File.exist?(marker)

      assert_no_difference "Snapshot.count" do
        post api_v1_project_snapshots_path(@project),
          params: { source: { kind: "current" }, request_key: SecureRandom.uuid }, as: :json
        assert_response :accepted
      end
      assert_equal snapshot.id, response.parsed_body.dig("data", "id")
    end
  end

  test "analyzer timeout marks the snapshot failed and removes its workspace" do
    original = ENV.values_at("CODE_UNIVERSE_PYTHON", "CODE_UNIVERSE_ANALYZER_TIMEOUT")
    create_project({ "sample.rb" => "class Sample; end\n" })
    Tempfile.create("slow-analyzer") do |script|
      script.write("#!/usr/bin/env python3.12\nimport time\ntime.sleep(10)\n")
      script.flush
      File.chmod(0o700, script.path)
      ENV["CODE_UNIVERSE_PYTHON"] = script.path
      script.close
      ENV["CODE_UNIVERSE_ANALYZER_TIMEOUT"] = "1"
      snapshot = analyze
      assert snapshot.failed?
      assert_equal "ANALYZER_TIMEOUT", snapshot.error_code
      assert_empty Dir.glob(SourceImport::Storage.root.join("work", "snapshot-#{snapshot.id}-*"))
    end
  ensure
    ENV["CODE_UNIVERSE_PYTHON"], ENV["CODE_UNIVERSE_ANALYZER_TIMEOUT"] = original
  end

  private

  def create_project(sources)
    Tempfile.create([ "source", ".zip" ], binmode: true) do |file|
      Zip::OutputStream.open(file.path) do |zip|
        sources.each do |name, source|
          zip.put_next_entry(name)
          zip.write(source)
        end
      end
      upload = Rack::Test::UploadedFile.new(file.path, "application/zip")
      post api_v1_projects_path, params: { project: { name: "Vertical", source_kind: "archive" }, archive_file: upload }
      assert_response :created
      @project = Project.find(response.parsed_body.dig("data", "id"))
    end
  end

  def analyze(force: false)
    key = SecureRandom.uuid
    perform_enqueued_jobs do
      post api_v1_project_snapshots_path(@project),
        params: { source: { kind: "current" }, request_key: key, force: }, as: :json
      assert_response :accepted
    end
    @project.snapshots.find_by!(request_key: key)
  end
end
