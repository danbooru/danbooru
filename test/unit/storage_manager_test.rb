require "test_helper"
require "socket"

class StorageManagerTest < ActiveSupport::TestCase
  def tempfile(data, &_block)
    file = Danbooru::Tempfile.new
    file.write(data)
    file.flush

    if block_given?
      yield file
      file.close
    else
      file
    end
  end

  context "StorageManager::Local" do
    setup do
      @storage_manager = StorageManager::Local.new(base_dir: @temp_dir, base_url: "/data")
    end

    context "#store method" do
      should "store the file" do
        @storage_manager.store(tempfile("data"), "test.txt")

        assert_equal("data", File.read("#{@temp_dir}/test.txt"))
      end

      should "overwrite the file if it already exists" do
        @storage_manager.store(tempfile("foo"), "test.txt")
        @storage_manager.store(tempfile("bar"), "test.txt")

        assert_equal("bar", File.read("#{@temp_dir}/test.txt"))
      end
    end

    context "#delete method" do
      should "delete the file" do
        @storage_manager.store(tempfile("data"), "test.txt")
        @storage_manager.delete("test.txt")

        assert_not(File.exist?("#{@temp_dir}/test.txt"))
      end

      should "not fail if the file doesn't exist" do
        assert_nothing_raised { @storage_manager.delete("dne.txt") }
      end
    end
  end

  context "StorageManager::SFTP" do
    # Start a Dropbear SSH server for each test. Dropbear runs as the current user, so it only accepts logins from that
    # user, with the key generated here.
    setup do
      # Dropbear ignores authorized_keys if any parent directory is writable by others, so this can't go in /tmp.
      @sftp_dir = Dir.mktmpdir("danbooru-test-sftp-", Dir.home)

      begin
        system("ssh-keygen", "-q", "-t", "ed25519", "-N", "", "-f", "#{@sftp_dir}/id_ed25519", exception: true)
        system("dropbearkey", "-t", "ed25519", "-f", "#{@sftp_dir}/host_key", out: File::NULL, err: File::NULL, exception: true)
      rescue Errno::ENOENT
        skip "ssh-keygen or dropbearkey isn't installed. Rebuild the development image to run the SFTP tests."
      end

      FileUtils.cp("#{@sftp_dir}/id_ed25519.pub", "#{@sftp_dir}/authorized_keys")
      port = TCPServer.open("127.0.0.1", 0) { |server| server.addr[1] }
      @sftp_pid = Process.spawn(
        "dropbear", "-F", "-E", "-s", "-p", "127.0.0.1:#{port}", "-r", "#{@sftp_dir}/host_key", "-D", @sftp_dir, "-P", "#{@sftp_dir}/dropbear.pid",
        in: File::NULL, out: File::NULL, err: "#{@sftp_dir}/dropbear.log",
      )

      # Dropbear writes its pid file once it's listening.
      deadline = 5.seconds.from_now
      until File.exist?("#{@sftp_dir}/dropbear.pid")
        if Process.wait(@sftp_pid, Process::WNOHANG)
          @sftp_pid = nil
          flunk("Dropbear failed to start: #{File.read("#{@sftp_dir}/dropbear.log")}")
        end

        flunk("Dropbear didn't start after 5 seconds") if Time.zone.now > deadline
        sleep 0.01
      end

      @storage_manager = StorageManager::SFTP.new("127.0.0.1", base_dir: "#{@sftp_dir}/files", ssh_options: {
        port: port,
        user: Etc.getpwuid(Process.uid).name,
        keys: ["#{@sftp_dir}/id_ed25519"],
        keys_only: true,
        verify_host_key: :never,
        auth_methods: %w[publickey],
      })
    end

    teardown do
      @storage_manager&.close_pool!

      if @sftp_pid
        Process.kill(:TERM, @sftp_pid)
        wait_for_fork(@sftp_pid)
      end

      # The permission tests leave read-only files and directories behind.
      if @sftp_dir
        FileUtils.chmod_R("u+rwx", @sftp_dir)
        FileUtils.rm_rf(@sftp_dir)
      end
    end

    should "reuse the same connection for multiple operations" do
      tempfile("blah") { |f| @storage_manager.store(f, "blah.txt") }
      @storage_manager.open("blah.txt").close
      @storage_manager.delete("blah.txt")

      assert_equal(1, File.read("#{@sftp_dir}/dropbear.log").scan("Child connection from").size)
    end

    should "not break when the process forks with open connections" do
      tempfile("before") { |f| @storage_manager.store(f, "fork.txt") }

      pid = fork { exit!(0) }
      assert_equal(true, wait_for_fork(pid).success?)

      tempfile("after") { |f| @storage_manager.store(f, "fork.txt") }
      file = @storage_manager.open("fork.txt")
      assert_equal("after", file.read)
      file.close
    end

    context "#store method" do
      should "store the file" do
        tempfile("blah") do |file|
          @storage_manager.store(file, "blah.txt")
        end

        file = @storage_manager.open("blah.txt")
        assert_equal("blah", file.read)
        file.close
      end

      should "overwrite the file if it already exists" do
        tempfile("foo") { |f| @storage_manager.store(f, "test.txt") }
        tempfile("bar") { |f| @storage_manager.store(f, "test.txt") }

        file = @storage_manager.open("test.txt")
        assert_equal("bar", file.read)
        file.close
      end

      should "restore the original file if overwriting it fails" do
        tempfile("original") { |f| @storage_manager.store(f, "test.txt") }

        # Close the pool so the next store creates a fresh connection we can instrument.
        @storage_manager.close_pool!

        # Wrap the SFTPConnection so that the second mv_f! call (temp → dest) fails; the first (backup) and third
        # (restore) calls succeed, so we can verify that the original file is restored if the move fails
        real_open = StorageManager::SFTP::SFTPConnection.method(:open)
        StorageManager::SFTP::SFTPConnection.define_singleton_method(:open) do |host, **ssh_options|
          conn = real_open.call(host, **ssh_options)
          mv_f_count = 0
          real_mv_f = conn.method(:mv_f!)

          conn.define_singleton_method(:mv_f!) do |src, dest|
            mv_f_count += 1

            raise "injected failure" if mv_f_count == 2
            real_mv_f.call(src, dest)
          end

          conn
        end

        assert_raises(RuntimeError) { tempfile("new") { |f| @storage_manager.store(f, "test.txt") } }

        file = @storage_manager.open("test.txt")
        assert_equal("original", file.read)
        file.close
      ensure
        StorageManager::SFTP::SFTPConnection.define_singleton_method(:open, real_open) if defined?(real_open) && real_open
      end

      should "create parent directories if they don't already exist" do
        tempfile("blah") do |file|
          @storage_manager.store(file, "a/b/c/d/blah.txt")
        end

        file = @storage_manager.open("a/b/c/d/blah.txt")
        assert_equal("blah", file.read)
        file.close
      end

      should "raise an error if a file exists where a parent directory is expected" do
        tempfile("data") { |f| @storage_manager.store(f, "conflict.txt") }

        assert_raises(RuntimeError) do
          tempfile("data") { |f| @storage_manager.store(f, "conflict.txt/nested.txt") }
        end
      end

      should "raise an error if the destination directory can't be written" do
        @storage_manager.with_connection do |sftp|
          sftp.mkdir_p!(@storage_manager.full_path("no_write"))
          sftp.setstat!(@storage_manager.full_path("no_write"), permissions: 0o555)
        end

        assert_raises(Net::SFTP::StatusException) do
          tempfile("data") { |f| @storage_manager.store(f, "no_write/test.txt") }
        end
      end
    end

    context "#delete method" do
      should "delete the file" do
        tempfile("blah") { |f| @storage_manager.store(f, "blah.txt") }
        @storage_manager.delete("blah.txt")

        assert_raises(RuntimeError) { @storage_manager.open("blah.txt") }
      end

      should "not fail if the file doesn't exist" do
        assert_nothing_raised { @storage_manager.delete("dne.txt") }
      end

      should "raise an error if the file can't be deleted due to permissions" do
        tempfile("secret") { |f| @storage_manager.store(f, "no_delete/file.txt") }
        @storage_manager.with_connection { |sftp| sftp.setstat!(@storage_manager.full_path("no_delete"), permissions: 0o555) }

        assert_raises(Net::SFTP::StatusException) { @storage_manager.delete("no_delete/file.txt") }
      end
    end

    context "#open method" do
      should "open and read the file" do
        tempfile("hello") { |f| @storage_manager.store(f, "hello.txt") }

        file = @storage_manager.open("hello.txt")
        assert_equal("hello", file.read)
        file.close
      end

      should "delete the temp file when it's closed" do
        tempfile("hello") { |f| @storage_manager.store(f, "hello.txt") }

        file = @storage_manager.open("hello.txt")
        path = file.path
        file.close

        assert_not(File.exist?(path))
      end

      should "raise an error if the file doesn't exist" do
        assert_raises(RuntimeError) { @storage_manager.open("missing.txt") }
      end

      should "raise an error if the file can't be opened due to permissions" do
        tempfile("secret") { |f| @storage_manager.store(f, "no_read.txt") }
        @storage_manager.with_connection { |sftp| sftp.setstat!(@storage_manager.full_path("no_read.txt"), permissions: 0o000) }

        assert_raises(Net::SFTP::StatusException) { @storage_manager.open("no_read.txt") }
      end
    end
  end

  context "StorageManager::Rclone" do
    setup do
      @dir = Dir.mktmpdir("danbooru-test-rclone-")
      @storage_manager = StorageManager::Rclone.new(remote: "local", bucket: @dir, base_dir: "/")
    end

    teardown do
      FileUtils.rm_rf(@dir)
    end

    context "#open method" do
      should "delete the temp file when it's closed" do
        tempfile("hello") { |f| @storage_manager.store(f, "hello.txt") }

        file = @storage_manager.open("hello.txt")
        path = file.path
        assert_equal("hello", file.read)
        file.close

        assert_not(File.exist?(path))
      end

      should "delete the temp file if the file doesn't exist" do
        Dir.mktmpdir do |tmpdir|
          Dir.stubs(:tmpdir).returns(tmpdir)

          assert_raises(StorageManager::Rclone::Error) { @storage_manager.open("missing.txt") }
          assert_equal([], Dir.children(tmpdir))
        end
      end
    end

    context "#copy method" do
      should "copy the file and delete the temp file" do
        File.write("#{@dir}/file.txt", "hello")

        Dir.mktmpdir do |tmpdir|
          Dir.stubs(:tmpdir).returns(tmpdir)
          @storage_manager.copy("file.txt", "copy.txt")

          assert_equal("hello", File.read("#{@dir}/copy.txt"))
          assert_equal([], Dir.children(tmpdir))
        end
      end
    end
  end

  context "StorageManager::SFTP#file_url" do
    should "return the URL without connecting to the server" do
      storage_manager = StorageManager::SFTP.new("sftp.invalid", base_dir: "/images", base_url: "https://cdn.example.com")

      assert_equal("https://cdn.example.com/original/test.jpg", storage_manager.file_url("/original/test.jpg"))
    end
  end

  context "StorageManager#file_url" do
    should "return nil if the storage manager doesn't have a base URL" do
      assert_nil(StorageManager::Local.new(base_dir: "/images").file_url("/original/test.jpg"))
    end

    should "return nil for the null storage manager" do
      assert_nil(StorageManager::Null.new.file_url("/original/test.jpg"))
    end
  end

  context "StorageManager::Mirror" do
    setup do
      @temp_dir1 = Dir.mktmpdir("danbooru-temp1-")
      @temp_dir2 = Dir.mktmpdir("danbooru-temp2-")

      @storage_manager = StorageManager::Mirror.new([
        StorageManager::Local.new(base_dir: @temp_dir1, base_url: "/data"),
        StorageManager::Local.new(base_dir: @temp_dir2, base_url: "/data"),
      ])
    end

    context "#store method" do
      should "store the file on both backends" do
        @storage_manager.store(tempfile("data"), "test.txt")

        assert_equal("data", File.read("#{@temp_dir1}/test.txt"))
        assert_equal("data", File.read("#{@temp_dir2}/test.txt"))
      end
    end

    context "#delete method" do
      should "delete the file from both backends" do
        @storage_manager.store(tempfile("data"), "test.txt")
        @storage_manager.delete("test.txt")

        assert_not(File.exist?("#{@temp_dir1}/test.txt"))
        assert_not(File.exist?("#{@temp_dir2}/test.txt"))
      end
    end

    context "#open method" do
      should "open the file from the first backend" do
        @storage_manager.store(tempfile("data"), "test.txt")

        assert_equal("data", @storage_manager.open("test.txt").read)
      end
    end
  end
end
