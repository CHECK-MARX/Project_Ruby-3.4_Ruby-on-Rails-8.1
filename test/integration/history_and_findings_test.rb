require "test_helper"
require "tmpdir"

class HistoryAndFindingsTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper

  setup do
    @admin = User.create!(email_address: "security@example.test", password: "security-password", role: :admin)
    @viewer = User.create!(email_address: "viewer-history@example.test", password: "viewer-password", role: :viewer)
    sign_in(@admin, "security-password")
    @project = Project.create!(name: "Example", slug: "sarif-example", source_kind: :archive,
      source_locator: SecureRandom.uuid, created_by: @admin)
    @snapshot = @project.snapshots.create!(request_key: SecureRandom.uuid, status: :completed, progress: 100)
  end

  test "SARIF maps exact paths and picks the narrowest method; viewers cannot upload or delete" do
    file = @snapshot.source_files.create!(path: "lib/user.rb", sha256: "0" * 64, language: "ruby",
      bytes: 100, line_count: 50, loc: 40, parse_status: "parsed")
    %w[class method].each do |kind|
      @snapshot.code_nodes.create!(source_file: file, stable_key: Analysis::Jsonl.key(kind, file.path),
        kind:, language: "ruby", name: kind, qualified_name: kind,
        start_line: kind == "method" ? 41 : 1, end_line: kind == "method" ? 44 : 50)
    end
    get findings_api_v1_snapshot_path(@snapshot)
    assert_equal "not_imported", response.parsed_body.dig("meta", "scan_status")

    sarif = {
      version: "2.1.0",
      runs: [ { tool: { driver: { name: "Fixture SAST" } }, results: [
        finding("lib/user.rb"), finding("lib/user.rb"), finding("https://example.test/lib/user.rb")
      ] } ]
    }
    Tempfile.create([ "results", ".sarif" ]) do |file_handle|
      file_handle.write(JSON.generate(sarif))
      file_handle.flush
      upload = Rack::Test::UploadedFile.new(file_handle.path, "application/json")
      perform_enqueued_jobs do
        post sarif_imports_api_v1_snapshot_path(@snapshot), params: { sarif_file: upload }
        assert_response :accepted
      end
      assert_equal 2, @snapshot.findings.count
      mapped = @snapshot.findings.find_by!(source_file: file)
      assert_equal "method", mapped.code_node.kind
      assert_equal 42, mapped.line
      assert_equal "high", mapped.severity
      assert_equal "<script>fixture</script>", mapped.message
      assert @snapshot.findings.exists?(source_file_id: nil)

      sign_in(@viewer, "viewer-password")
      post sarif_imports_api_v1_snapshot_path(@snapshot), params: { sarif_file: upload }
      assert_response :forbidden
      delete api_v1_snapshot_path(@snapshot)
      assert_response :forbidden
    end
  end

  test "Git history resolves exact commits and compares added modified and deleted files" do
    Dir.mktmpdir("mounted-test") do |root|
      old_root = ENV["CODE_UNIVERSE_REPO_ROOT"]
      ENV["CODE_UNIVERSE_REPO_ROOT"] = root
      repo = File.join(root, "example")
      Dir.mkdir(repo)
      git(repo, "init", "--initial-branch=main")
      File.write(File.join(repo, "changed.rb"), "def value = 1\n")
      File.write(File.join(repo, "removed.rb"), "def removed = true\n")
      first = commit(repo, "First")
      File.write(File.join(repo, "changed.rb"), "def value = 2\n")
      File.write(File.join(repo, "added.rb"), "def added = true\n")
      File.unlink(File.join(repo, "removed.rb"))
      second = commit(repo, "Second")

      source = MountedSource.create!(name: "Fixture", relative_path: "example")
      project = Project.create!(name: "Git fixture", slug: "git-fixture", source_kind: :mounted,
        source_locator: source.id.to_s, created_by: @admin)
      get history_api_v1_project_path(project)
      assert_response :success
      assert_equal [ second, first ], response.parsed_body.fetch("data").pluck("commit_sha")

      snapshots = [ first, second ].map do |sha|
        key = SecureRandom.uuid
        perform_enqueued_jobs do
          post api_v1_project_snapshots_path(project),
            params: { source: { kind: "commit", revision: sha }, request_key: key }, as: :json
          assert_response :accepted
        end
        project.snapshots.find_by!(request_key: key).tap { |snapshot| assert snapshot.completed?, snapshot.error_code }
      end
      get compare_api_v1_project_path(project), params: { from: snapshots[0].id, to: snapshots[1].id }
      assert_response :success
      files = response.parsed_body.dig("data", "changes").select { |change| change["kind"] == "file" }
      assert_equal({ "added.rb" => "added", "changed.rb" => "modified", "removed.rb" => "deleted" },
        files.to_h { |file_row| file_row.values_at("path", "change") })
    ensure
      project&.snapshots&.each { |snapshot| SourceImport::Storage.remove_snapshot(snapshot) }
      ENV["CODE_UNIVERSE_REPO_ROOT"] = old_root
    end
  end

  private

  def sign_in(user, password)
    post session_path, params: { email_address: user.email_address, password: password }
    assert_response :redirect
  end

  def finding(uri)
    {
      ruleId: "TEST-01", level: "error", message: { text: "<script>fixture</script>" },
      locations: [ { physicalLocation: { artifactLocation: { uri: }, region: { startLine: 42 } } } ]
    }
  end

  def git(repo, *arguments)
    output, status = Open3.capture2e("git", "-C", repo, *arguments)
    assert status.success?, output
    output.strip
  end

  def commit(repo, message)
    git(repo, "add", "-A")
    git(repo, "-c", "user.name=Fixture", "-c", "user.email=fixture@example.test", "commit", "-m", message)
    git(repo, "rev-parse", "HEAD")
  end
end
