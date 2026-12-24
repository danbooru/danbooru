require "test_helper"

class ServerStatusTest < ActiveSupport::TestCase
  # Set environment variables while running the block.
  def with_env(variables)
    original = variables.to_h { |name, _value| [name, ENV.fetch(name, nil)] }
    ENV.update(variables)
    yield
  ensure
    ENV.update(original)
  end

  context "ServerStatus" do
    should "use the pod and node names from the environment under Kubernetes" do
      with_env("KUBERNETES_SERVICE_HOST" => "10.0.0.1", "K8S_POD_NAME" => "danbooru-abc", "K8S_NODE_NAME" => "node-1") do
        status = ServerStatus.new

        assert_equal("kubernetes", status.environment)
        assert_equal("danbooru-abc", status.container_name)
        assert_equal("node-1", status.node_name)
      end
    end

    should "not know the node name under Docker" do
      with_env("KUBERNETES_SERVICE_HOST" => nil, "DOCKER" => "true") do
        assert_equal("docker", ServerStatus.new.environment)
        assert_nil(ServerStatus.new.node_name)
      end
    end

    should "use the hostname as the node name outside of a container" do
      ServerStatus.any_instance.stubs(:docker?).returns(false)

      with_env("KUBERNETES_SERVICE_HOST" => nil) do
        assert_equal("bare-metal", ServerStatus.new.environment)
        assert_equal("www.example.com", ServerStatus.new.node_name)
        assert_nil(ServerStatus.new.container_name)
      end
    end

    should "say which required program isn't installed" do
      ServerStatus.any_instance.stubs(:exiftool_version).returns(nil)
      ServerStatus.any_instance.stubs(:ffmpeg_version).returns(nil)
      ServerStatus.any_instance.stubs(:mkvmerge_version).returns(nil)
      assert_equal("ExifTool not installed", ServerStatus.new.instance_error)

      ServerStatus.any_instance.stubs(:exiftool_version).returns("13.00")
      assert_equal("FFmpeg not installed", ServerStatus.new.instance_error)

      ServerStatus.any_instance.stubs(:ffmpeg_version).returns("8.0")
      assert_equal("Mkvmerge not installed", ServerStatus.new.instance_error)

      ServerStatus.any_instance.stubs(:mkvmerge_version).returns("mkvmerge v90")
      assert_nil(ServerStatus.new.instance_error)
    end

    should "leave out the Postgres info when the database is down" do
      without_database do
        status = ServerStatus.new

        assert_equal(false, status.postgres_up?)
        assert_match(/connection/i, status.postgres_error)
        assert_nil(status.postgres_version)
        assert_nil(status.postgres_active_connections)
        assert_nil(status.pending_migrations)
        assert_nil(status.unknown_migrations)
        assert_nil(status.postgres_connection_stats)
      end
    end
  end
end
