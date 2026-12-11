require "test_helper"

class SnapshotTest < ActiveSupport::TestCase
  test "database guards state and request identity independently of model validation" do
    user = User.create!(email_address: "admin@example.test", password: "long-password", role: :admin)
    project = Project.create!(name: "Example", slug: "example", source_kind: :archive,
      source_locator: SecureRandom.uuid, created_by: user)
    snapshot = project.snapshots.create!(request_key: SecureRandom.uuid)
    assert snapshot.queued?
    assert_equal 0, snapshot.progress

    assert_raises ActiveRecord::StatementInvalid do
      Snapshot.transaction(requires_new: true) { snapshot.update_columns(status: "unknown") }
    end
    assert_raises ActiveRecord::RecordNotUnique do
      Snapshot.transaction(requires_new: true) do
        Snapshot.insert_all!([ { project_id: project.id, request_key: snapshot.request_key } ])
      end
    end
  end
end
