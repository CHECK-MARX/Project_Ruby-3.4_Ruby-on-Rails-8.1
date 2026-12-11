require "test_helper"

class AdminDirectoryPickerTest < ActionDispatch::IntegrationTest
  setup do
    @previous_root = ENV["CODE_UNIVERSE_REPO_ROOT"]
    @root = Dir.mktmpdir("directory-picker")
    ENV["CODE_UNIVERSE_REPO_ROOT"] = @root
    @previous_windows_folder_root = ENV["CODE_UNIVERSE_WINDOWS_FOLDER_ROOT"]
    @previous_windows_folders = ENV["CODE_UNIVERSE_WINDOWS_FOLDERS"]
    FileUtils.mkdir_p(File.join(@root, "team", "sample project"))
    File.write(File.join(@root, "ordinary-file.rb"), "# test fixture")
    File.symlink(File.join(@root, "team"), File.join(@root, "symbolic-alias"))
    @user = User.create!(email_address: "directory-picker@example.test", password: "picker-password", role: :admin)
  end

  teardown do
    ENV["CODE_UNIVERSE_REPO_ROOT"] = @previous_root
    ENV["CODE_UNIVERSE_WINDOWS_FOLDER_ROOT"] = @previous_windows_folder_root
    ENV["CODE_UNIVERSE_WINDOWS_FOLDERS"] = @previous_windows_folders
    FileUtils.remove_entry(@root) if @root
  end

  test "administrator browses one level and registers a nested directory" do
    sign_in
    get directories_admin_settings_path
    assert_response :success
    assert_select "turbo-frame#mounted-source-directories" do
      assert_select "a", text: "team"
      assert_select "a", text: "sample project", count: 0
    end
    assert_no_match(/ordinary-file|symbolic-alias/, response.body)

    get directories_admin_settings_path, params: { directory: "team" }
    assert_response :success
    assert_select "a", text: "sample project"
    get directories_admin_settings_path, params: { directory: "team/sample project" }
    assert_response :success
    assert_select "button[data-directory-path='team/sample project']", text: "このフォルダーを選択"

    assert_difference "MountedSource.count", 1 do
      post register_source_admin_settings_path, params: { mounted_source: { name: "Selected project", relative_path: "team/sample project" } }
    end
    assert_redirected_to admin_settings_path
    get new_project_path
    assert_select "select#project_source_id option", text: "Selected project"
  end

  test "picker rejects traversal, absolute paths and symbolic aliases" do
    sign_in
    [ "../", "/", "symbolic-alias", "missing" ].each do |directory|
      get directories_admin_settings_path, params: { directory: }
      assert_response :unprocessable_content
      assert_select "turbo-frame#mounted-source-directories [role=alert]"
      assert_select "button[data-directory-path]", count: 0
    end
  end

  test "directory names require administrator access" do
    get directories_admin_settings_path
    assert_redirected_to new_session_path

    @user.update!(role: :viewer)
    sign_in
    get directories_admin_settings_path
    assert_response :forbidden
    assert_no_match(/sample project|symbolic-alias/, response.body)
  end

  test "new projects initially offer a folder chooser and hide the ZIP field" do
    sign_in
    get new_project_path
    assert_response :success
    assert_select "select#project_source_kind option[value=folder][selected]"
    assert_select "a[href='codeuniverse-folder:choose']", text: "Windows のフォルダーを選択"
    assert_select "input[webkitdirectory]", count: 0
    assert_select "[data-source-kind=archive][hidden] input#archive_file[disabled]"
  end

  test "an approved Windows directory remains a live mounted source across projects" do
    id = "e11405c4f60e4ae9a1ef33d3d48cf847"
    name = "Project_Ruby 3.4_Ruby on Rails 8.1"
    root = File.join(@root, "windows-folders")
    ENV["CODE_UNIVERSE_WINDOWS_FOLDER_ROOT"] = root
    ENV["CODE_UNIVERSE_WINDOWS_FOLDERS"] = { id => name }.to_json
    FileUtils.mkdir_p(File.join(root, id))
    file = File.join(root, id, "from_windows.rb")
    File.write(file, "# original folder")
    sign_in

    get new_project_path, params: { windows_folder_id: id }
    assert_select "select#project_windows_folder_id option[selected]", text: name
    assert_difference "MountedSource.count", 1 do
      2.times do
        post projects_path, params: { project: { name:, source_kind: "folder", windows_folder_id: id } }
        assert_response :see_other
      end
    end

    first, second = Project.where(name:).order(:id).to_a
    assert_equal "project-ruby-3-4-ruby-on-rails-8-1", first.slug
    assert_match(/\A#{Regexp.escape(first.slug)}-[0-9a-f]{8}\z/, second.slug)
    assert first.mounted?
    assert_equal first.mounted_source, second.mounted_source
    File.write(file, "# changed in original folder")
    Dir.mktmpdir do |destination|
      SourceImport::Local.new(first.mounted_source, destination).extract!
      assert_equal "# changed in original folder", File.read(File.join(destination, "from_windows.rb"))
    end
  end

  test "Windows folder project registration rejects an arbitrary path or unknown identifier" do
    sign_in
    [ "C:/Users", "ffffffffffffffffffffffffffffffff" ].each do |identifier|
      assert_no_difference [ "Project.count", "MountedSource.count" ] do
        post projects_path, params: { project: { name: "Unapproved", source_kind: "folder", windows_folder_id: identifier } }
        assert_response :unprocessable_content
      end
    end
  end

  private

  def sign_in
    post session_path, params: { email_address: @user.email_address, password: "picker-password" }
    assert_response :redirect
  end
end
