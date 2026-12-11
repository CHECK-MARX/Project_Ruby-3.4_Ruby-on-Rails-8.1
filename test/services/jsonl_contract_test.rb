require "test_helper"

class JsonlContractTest < ActiveSupport::TestCase
  test "protocol rejects an unexpected record without saving any files" do
    user = User.create!(email_address: "contract@example.test", password: "contract-password", role: :admin)
    project = Project.create!(name: "Contract", slug: "contract", source_kind: :archive,
      source_locator: SecureRandom.uuid, created_by: user)
    snapshot = project.snapshots.create!(request_key: SecureRandom.uuid)
    Tempfile.create("jsonl-contract") do |file|
      file.write(JSON.generate(type: "meta", protocol_version: 1, analyzer_version: "1.0.0") + "\n")
      file.write(JSON.generate(type: "unknown") + "\n")
      file.flush
      error = assert_raises(ApplicationError) { Analysis::JsonlIngestor.new(snapshot, File.dirname(file.path), []).import!(file.path) }
      assert_equal "INVALID_ANALYSIS_OUTPUT", error.code
      assert_empty snapshot.source_files
    end
  end
end
