require "test_helper"
require "securerandom"

class ProjectAccessTest < ActionDispatch::IntegrationTest
  setup do
    @admin = User.create!(email_address: "admin@example.test", password: "admin-password", role: :admin)
    @viewer = User.create!(email_address: "viewer@example.test", password: "viewer-password", role: :viewer)
    @source = MountedSource.create!(name: "Demo", relative_path: "demo")
    @project = Project.create!(name: "Example", slug: "example", source_kind: :mounted,
      source_locator: @source.id.to_s, created_by: @admin)
  end

  test "HTML redirects to sign in and API returns a JSON 401" do
    get projects_path
    assert_redirected_to new_session_path

    get api_v1_projects_path
    assert_response :unauthorized
    assert_equal "UNAUTHENTICATED", response.parsed_body.dig("error", "code")
  end

  test "viewer reads projects but cannot create, analyze or delete" do
    sign_in(@viewer, "viewer-password")
    get api_v1_projects_path
    assert_response :success
    assert_equal [ @project.id ], response.parsed_body.fetch("data").map { |project| project.fetch("id") }
    assert_not response.parsed_body.fetch("data").first.key?("source_locator")

    post api_v1_projects_path, params: { project: { name: "Blocked", source_kind: "mounted", source_id: @source.id } }, as: :json
    assert_response :forbidden
    post api_v1_project_snapshots_path(@project), params: request_payload, as: :json
    assert_response :forbidden
    delete api_v1_project_path(@project), as: :json
    assert_response :forbidden
  end

  test "admin can register a mounted project and resubmit the same request key" do
    sign_in(@admin, "admin-password")
    post api_v1_projects_path, params: { project: { name: "Another", source_kind: "mounted", source_id: @source.id } }, as: :json
    assert_response :created
    assert_equal "Another", response.parsed_body.dig("data", "name")

    payload = request_payload
    assert_difference "Snapshot.count", 1 do
      2.times do
        post api_v1_project_snapshots_path(@project), params: payload, as: :json
        assert_response :accepted
      end
    end
    snapshot = @project.snapshots.find_by!(request_key: payload[:request_key])
    assert_equal snapshot.id, response.parsed_body.dig("data", "id")
    get api_v1_snapshot_path(snapshot)
    assert_response :success
    assert_equal "queued", response.parsed_body.dig("data", "status")
  end

  private

  def sign_in(user, password)
    post session_path, params: { email_address: user.email_address, password: password }
    assert_response :redirect
  end

  def request_payload
    { source: { kind: "current" }, request_key: SecureRandom.uuid }
  end
end
