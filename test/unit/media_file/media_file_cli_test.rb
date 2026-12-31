require "test_helper"

class MediaFileCliTest < ActiveSupport::TestCase
  # Run a command that should succeed and return its output.
  def run_cli(*args, stdout: StringIO.new, env: {})
    stderr = StringIO.new
    assert_equal(true, MediaFile::CLI.run!(*args, stdout:, stderr:, env:), stderr.string)
    stdout.string
  end

  # Run a command and return whether it succeeded, and its error output.
  def run_with_errors(*args)
    stderr = StringIO.new
    [MediaFile::CLI.run!(*args, stdout: StringIO.new, stderr:), stderr.string]
  end

  context "CLI" do
    should "work when called with bin/media-ls" do
      assert_equal(true, system(Rails.root.join("bin/media-ls --help > /dev/null 2>&1").to_s))
    end

    should "print the available options and columns with --help" do
      output = run_cli("--help")

      assert_match(/^ +-s, --sort=COL/, output)
      assert_match(/^    type, dir, permissions/, output)
    end

    should "list every kind of test file without errors" do
      stdout = StringIO.new
      assert_equal(true, MediaFile::CLI.run!(*%w[test/files], stdout:))
      assert_equal(true, MediaFile::CLI.run!(*%w[test/files -lh -u si -p 3], stdout:))
      assert_equal(true, MediaFile::CLI.run!(*%w[test/files -lR], stdout:))
      assert_equal(true, MediaFile::CLI.run!(*%w[test/files/ -c mpixels,name -g type,dimensions -s user,size], stdout:))
    end

    should "list symlinks to files" do
      Dir.mktmpdir do |dir|
        FileUtils.touch("#{dir}/a.txt")
        File.symlink("#{dir}/a.txt", "#{dir}/b.txt")

        assert_equal(%w[NAME a.txt b.txt], run_cli(dir, "-c", "name").split)
      end
    end

    should "print an error for invalid arguments" do
      assert_equal([false, "invalid option: --invalid-option\n"], run_with_errors("--invalid-option"))
      assert_equal([false, "invalid columns: foo, bar\n"], run_with_errors("-c", "name,foo,bar"))
      assert_equal([false, "invalid columns: foo\n"], run_with_errors("-g", "foo"))
      assert_equal([false, "invalid sort option: foo:desc\n"], run_with_errors("-s", "foo:desc"))
      assert_equal([false, "invalid argument: --color=sometimes\n"], run_with_errors("--color=sometimes"))
      assert_equal([false, "\"test/files/missing.jpg\": no such file or directory\n"], run_with_errors("test/files/missing.jpg"))
    end

    should "succeed when the output is closed early" do
      reader, writer = IO.pipe
      reader.close
      stderr = StringIO.new

      assert_equal(true, MediaFile::CLI.run!("test/files/jpg/test.jpg", stdout: writer, stderr:))
      assert_equal("", stderr.string)
    ensure
      writer&.close
    end

    should "produce aligned table output by default" do
      assert_equal(<<~EOS, run_cli("test/files/gif/test-animated-1.2s.gif").gsub(/ +$/, ""))
        TYPE   SIZE  DIMENSIONS  DURATION  NAME
         gif  84661   241 x 286       1.2  test-animated-1.2s.gif
      EOS
    end

    should "list the files in a directory, but not in its subdirectories unless --recursive is given" do
      Dir.mktmpdir do |dir|
        FileUtils.mkdir("#{dir}/sub")
        FileUtils.touch(["#{dir}/a.txt", "#{dir}/sub/b.txt"])

        assert_equal(%w[NAME sub a.txt], run_cli(dir, "-c", "name").split)
        assert_equal(["#{dir}/sub", "#{dir}/a.txt", "#{dir}/sub/b.txt"], run_cli(dir, "-R", "-c", "path").lines.map(&:strip).grep(/^\S+[^:]$/).without("PATH"))
      end
    end

    should "sort by the given columns in the given direction" do
      files = %w[test/files/jpg/test.jpg test/files/jpg/test-blank.jpg test/files/jpg/test-large.jpg]

      assert_equal(%w[NAME test-blank.jpg test-large.jpg test.jpg], run_cli(*files, "-c", "name").split)
      assert_equal(%w[NAME test-blank.jpg test.jpg test-large.jpg], run_cli(*files, "-c", "name", "-s", "size").split)
      assert_equal(%w[NAME test-large.jpg test.jpg test-blank.jpg], run_cli(*files, "-c", "name", "-s", "size:desc").split)
      assert_equal(%w[NAME test.jpg test-large.jpg test-blank.jpg], run_cli(*files, "-c", "name", "-s", "type:asc,name:desc").split)
    end

    should "print each group under its own heading" do
      assert_equal(<<~EOS, run_cli("test/files/png/test.png", "test/files/jpg/test.jpg", "test/files/jpg/test-blank.jpg", "-g", "type", "-c", "name").gsub(/ +$/, ""))
        jpg:
        NAME
        test-blank.jpg
        test.jpg

        png:
        NAME
        test.png
      EOS
    end

    should "print sizes and durations in the requested units and precision" do
      gif = "test/files/gif/test-animated-1.2s.gif"

      assert_equal(%w[SIZE DURATION 84661 1.2], run_cli(gif, "-c", "size,duration").split)
      assert_equal(%w[SIZE DURATION 82.7 KiB 0:01.2], run_cli(gif, "-h", "-c", "size,duration").split)
      assert_equal(%w[SIZE DURATION 84.661 KB 0:01.200], run_cli(gif, "-h", "-u", "si", "-p", "3", "-c", "size,duration").split)
      assert_equal(%w[SIZE DURATION 83 KiB 0:01], run_cli(gif, "-h", "-p", "0", "-c", "size,duration").split)
    end

    should "print one line per property with --detailed" do
      output = run_cli("test/files/jpg/test.jpg", "test/files/png/test.png", "-d", "-g", "type", "-c", "metadata,name,mpixels")

      assert_match(/\Ajpg:\n======== \S+test\.jpg\nName +: test\.jpg\nMpixels +: 0\.2\n/, output)
      assert_match(/^Metadata:File:Image Width +: 500$/, output)
      assert_match(/\n\npng:\n======== \S+test\.png\nName +: test\.png\n/, output)
    end

    should "print metadata as JSON in a table" do
      output = run_cli("test/files/jpg/test.jpg", "-c", "metadata")
      assert_equal(500, output.lines.second.parse_json["File:ImageWidth"])
    end

    should "colorize names using LS_COLORS" do
      Dir.mktmpdir do |dir|
        FileUtils.mkdir("#{dir}/folder")
        FileUtils.touch(%w[a.jpg b.txt c.sh].map { |name| "#{dir}/#{name}" })
        FileUtils.chmod("+x", "#{dir}/c.sh")
        env = { "LS_COLORS" => "di=01;34:ex=01;32:*.jpg=01;35" }

        output = run_cli(dir, "--color=always", "-c", "type,name", env:)
        assert_includes(output, "dir  \e[01;34mfolder\e[0m\n")
        assert_includes(output, "\e[01;35ma.jpg\e[0m\n")
        assert_includes(output, "\e[0mb.txt\e[0m\n")
        assert_includes(output, "\e[01;32mc.sh\e[0m\n")

        assert_includes(run_cli(dir, "--color=always", "-c", "name", env: { "LS_COLORS" => "fi=33" }), "\e[33mb.txt\e[0m\n")
      end
    end

    should "only use colors by default when printing to a terminal without NO_COLOR" do
      env = { "LS_COLORS" => "*.jpg=01;35" }
      terminal = StringIO.new
      terminal.stubs(:tty?).returns(true)

      assert_not_includes(run_cli("test/files/jpg/test.jpg", env:), "\e[")
      assert_includes(run_cli("test/files/jpg/test.jpg", env:, stdout: terminal), "\e[01;35mtest.jpg\e[0m")

      terminal.reopen(+"")
      assert_not_includes(run_cli("test/files/jpg/test.jpg", env: { **env, "NO_COLOR" => "1" }, stdout: terminal), "\e[")

      terminal.reopen(+"")
      assert_not_includes(run_cli("test/files/jpg/test.jpg", "--color=never", env:, stdout: terminal), "\e[")
    end

    should "show the type and permissions of files and directories" do
      Dir.mktmpdir do |dir|
        FileUtils.mkdir("#{dir}/folder", mode: 0o750)
        FileUtils.touch("#{dir}/file.txt")
        FileUtils.chmod(0o604, "#{dir}/file.txt")

        assert_equal(%w[PERMISSIONS NAME drwxr-x--- folder -rw----r-- file.txt], run_cli(dir, "-c", "permissions,name").split)
      end
    end

    should "produce json output" do
      stdout = StringIO.new
      assert_equal(true, MediaFile::CLI.run!(*%w[test/files/jpg/test.jpg -j -c name,size], stdout:))
      assert_equal([{ "name" => "test.jpg", "size" => 28_086 }], stdout.tap(&:rewind).read.parse_json)
    end
  end
end
