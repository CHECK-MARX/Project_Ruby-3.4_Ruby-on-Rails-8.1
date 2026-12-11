require "test_helper"
require "tempfile"
require "tmpdir"
require "zip"

class ArchiveTest < ActiveSupport::TestCase
  test "archive rejects entries that escape the import root" do
    [ "../escape.rb", "/absolute.rb", "C:/drive.rb", "safe/../../escape.rb" ].each do |name|
      archive(name) do |file, root|
        error = assert_raises(ApplicationError) { SourceImport::Archive.new(file.path, root).extract! }
        assert_equal "INVALID_ARCHIVE_PATH", error.code
        assert_empty Dir.children(root)
      end
    end
  end

  test "archive rejects entries marked as symbolic links" do
    archive("link.rb", unix_mode: 0o120777) do |file, root|
      error = assert_raises(ApplicationError) { SourceImport::Archive.new(file.path, root).extract! }
      assert_equal "INVALID_ARCHIVE_PATH", error.code
      assert_empty Dir.children(root)
    end
  end

  test "archive validates content size and checksum" do
    archive("main.rb", crc: 0) do |file, root|
      error = assert_raises(ApplicationError) { SourceImport::Archive.new(file.path, root).extract! }
      assert_equal "INVALID_ARCHIVE", error.code
    end
    archive("main.rb") do |file, root|
      assert_equal [ "main.rb" ], SourceImport::Archive.new(file.path, root).extract!
      assert_equal "puts :demo\n", File.read(File.join(root, "main.rb"))
    end
  end

  test "archive rejects files at the configured single-source limit" do
    previous = ENV["CODE_UNIVERSE_SINGLE_FILE_LIMIT"]
    ENV["CODE_UNIVERSE_SINGLE_FILE_LIMIT"] = "3"
    archive("main.rb") do |file, root|
      error = assert_raises(ApplicationError) { SourceImport::Archive.new(file.path, root).extract! }
      assert_equal "ARCHIVE_TOO_LARGE", error.code
      assert_empty Dir.children(root)
    end
  ensure
    ENV["CODE_UNIVERSE_SINGLE_FILE_LIMIT"] = previous
  end

  private

  def archive(name, unix_mode: 0o100644, crc: nil)
    bytes = "puts :demo\n"
    crc ||= Zlib.crc32(bytes)
    common = [ 0, 0, 0, 0x21, crc, bytes.bytesize, bytes.bytesize, name.bytesize, 0 ]
    local = [ 0x04034b50, 20, *common ].pack("Vv5V3v2") + name + bytes
    central = [ 0x02014b50, 0x0314, 20, *common, 0, 0, 0, unix_mode << 16, 0 ].pack("Vv6V3v5V2") + name
    eocd = [ 0x06054b50, 0, 0, 1, 1, central.bytesize, local.bytesize, 0 ].pack("Vv4V2v")

    Tempfile.create([ "archive-test", ".zip" ], binmode: true) do |file|
      file.write(local + central + eocd)
      file.flush
      Dir.mktmpdir("archive-test") { |root| yield file, root }
    end
  end
end
