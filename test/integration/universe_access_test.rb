require "test_helper"

class UniverseAccessTest < ActionDispatch::IntegrationTest
  setup do
    @user = User.create!(email_address: "universe@example.test", password: "universe-password", role: :viewer)
    @snapshot = make_snapshot("first")
    @elsewhere = make_snapshot("second")
    @file = make_file(@snapshot, "sample.rb")
    @private_file = make_file(@elsewhere, "private.rb")
    source = SourceImport::Storage.snapshot_path(@snapshot)
    FileUtils.mkdir_p(source)
    File.binwrite(source.join(@file.path), [ "# <script>window.executed = true</script>", *Array.new(259, "# line") ].join("\n"))
  end

  teardown do
    SourceImport::Storage.remove_snapshot(@snapshot)
  end

  test "source requires login, is scoped by snapshot, and returns only 200 plain lines" do
    get file_content_api_v1_snapshot_path(@snapshot, file_id: @file.id)
    assert_response :unauthorized

    sign_in
    get file_content_api_v1_snapshot_path(@snapshot, file_id: @private_file.id)
    assert_response :not_found

    get file_content_api_v1_snapshot_path(@snapshot, file_id: @file.id), params: { start_line: 1, end_line: 999 }
    assert_response :success
    assert_includes response.headers.fetch("Cache-Control"), "no-store"
    data = response.parsed_body.fetch("data")
    assert_equal 200, data.fetch("lines").size
    assert_equal "# <script>window.executed = true</script>", data.fetch("lines").first.fetch("text")
  end

  test "huge symbol views fall back to file level and keep link endpoints in the payload" do
    rows = 1_001.times.map do |i|
      { snapshot_id: @snapshot.id, source_file_id: @file.id, stable_key: Analysis::Jsonl.key("symbol", i),
        kind: "function", language: "ruby", name: "Function #{i}", qualified_name: "Function#{i}" }
    end
    CodeNode.insert_all!(rows)
    @snapshot.code_nodes.create!(source_file: @file, stable_key: Analysis::Jsonl.key("file", @file.path),
      kind: "file", language: "ruby", name: @file.path, qualified_name: @file.path)
    sign_in

    get graph_api_v1_snapshot_path(@snapshot), params: { level: "symbol" }
    assert_response :success
    data = response.parsed_body.fetch("data")
    assert_equal "file", data.fetch("level")
    assert data.fetch("truncated")
    assert_equal [ "file" ], data.fetch("nodes").pluck("kind")
  end

  private

  def sign_in
    post session_path, params: { email_address: @user.email_address, password: "universe-password" }
    assert_response :redirect
  end

  def make_snapshot(slug)
    project = Project.create!(name: slug, slug:, source_kind: :archive, source_locator: SecureRandom.uuid, created_by: @user)
    project.snapshots.create!(request_key: SecureRandom.uuid, status: "completed", progress: 100)
  end

  def make_file(snapshot, path)
    snapshot.source_files.create!(path:, sha256: "0" * 64, language: "ruby", bytes: 2000,
      line_count: 260, loc: 260, parse_status: "parsed")
  end
end
