require "test_helper"

class StorageSecurityTest < ActiveSupport::TestCase
  test "registered roots and local trees reject symbolic links" do
    root_setting = ENV["CODE_UNIVERSE_REPO_ROOT"]
    Dir.mktmpdir("source-root") do |root|
      Dir.mktmpdir("separate-directory") do |elsewhere|
        ENV["CODE_UNIVERSE_REPO_ROOT"] = root
        File.symlink(elsewhere, File.join(root, "alias"))
        source = MountedSource.new(name: "Alias", relative_path: "alias")
        error = assert_raises(ApplicationError) { SourceImport::Mount.resolve!(source) }
        assert_equal "SOURCE_OUTSIDE_ALLOWLIST", error.code

        real = File.join(root, "real")
        Dir.mkdir(real)
        File.symlink(elsewhere, File.join(real, "alias"))
        source.relative_path = "real"
        Dir.mktmpdir("snapshot-data") do |dest|
          error = assert_raises(ApplicationError) { SourceImport::Local.new(source, dest).extract! }
          assert_equal "SOURCE_OUTSIDE_ALLOWLIST", error.code
        end
      end
    end
  ensure
    ENV["CODE_UNIVERSE_REPO_ROOT"] = root_setting
  end

  test "deleting the last snapshot removes its source and ZIP and leaves an audit record" do
    user = User.create!(email_address: "storage@example.test", password: "secure-password", role: :admin)
    project = Project.create!(name: "Storage", slug: "storage", source_kind: :archive,
      source_locator: SecureRandom.uuid, created_by: user)
    snapshot = project.snapshots.create!(request_key: SecureRandom.uuid,
      status: "completed", progress: 100, finished_at: Time.current)
    archive = SourceImport::Storage.archive_path(project.source_locator)
    source = SourceImport::Storage.snapshot_path(snapshot)
    FileUtils.mkdir_p(archive.dirname)
    File.binwrite(archive, "fixture")
    FileUtils.mkdir_p(source)
    File.binwrite(source.join("sample.rb"), "# fixture")

    DataRemoval.snapshot!(snapshot, actor: user)

    assert_not Snapshot.exists?(snapshot.id)
    assert_not archive.exist?
    assert_not source.exist?
    assert AuditEvent.exists?(actor: user, action: "snapshot.deleted", target_id: snapshot.id)
  ensure
    FileUtils.rm_f(archive) if archive
    SourceImport::Storage.remove_snapshot(snapshot) if snapshot
  end
end
