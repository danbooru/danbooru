require "test_helper"

class StatusControllerTest < ActionDispatch::IntegrationTest
  context "The status controller" do
    should "work for a html response" do
      get status_path

      assert_response :success
      assert_select "h1", text: "Status"
    end

    should "work for a json response" do
      get status_path(format: :json)

      assert_response :success
      assert_equal("test", response.parsed_body.dig("instance", "rails_environment"))
    end

    should "work for an xml response" do
      get status_path(format: :xml)

      assert_response :success
      assert_equal("test", response.parsed_body.at("instance rails-environment").text)
    end

    should "work for a header containing invalid UTF-8 characters" do
      get status_path(format: :json), headers: { "User-Agent": "Portim\xE3o".dup.force_encoding("ASCII-8BIT") }

      assert_response :success
      assert_equal("Portim\uFFFDo", response.parsed_body.dig("headers", "User-Agent"))

      get status_path, headers: { "User-Agent": "Portim\xE3o".dup.force_encoding("ASCII-8BIT") }
      assert_response :success
    end

    should "show the commit date as the build date" do
      Rails.application.config.x.stubs(:git_date).returns(Time.utc(2026, 12, 1, 12, 34, 56))
      get status_path(format: :json)

      assert_response :success
      assert_equal("2026-12-01T12:34:56.000Z", response.parsed_body.dig("version", "docker_image_build_date"))
    end

    should "link to the commit that's running" do
      Rails.application.config.x.stubs(:git_hash).returns("0123456789abcdef0123456789abcdef01234567")
      Rails.application.config.x.stubs(:git_date).returns(2.days.ago)
      get status_path

      assert_response :success
      assert_select "summary a[href='#{Danbooru.config.source_code_url}/commits/0123456789abcdef0123456789abcdef01234567']", text: "0123456"
      assert_select "summary", text: /updated 2 days ago/
    end

    should "leave out the build date when it isn't known" do
      Rails.application.config.x.stubs(:git_hash).returns("0123456789abcdef0123456789abcdef01234567")
      Rails.application.config.x.stubs(:git_date).returns(nil)
      get status_path

      assert_response :success
      assert_select "summary", text: /\A\s*Version:\s+0123456\s*\z/
    end

    should "show the version as unknown when it isn't known" do
      Rails.application.config.x.stubs(:git_hash).returns(nil)
      get status_path

      assert_response :success
      assert_select "summary", text: /\A\s*Version:\s+Unknown\s*\z/
    end

    should "show an error when a required program isn't installed" do
      ServerStatus.any_instance.stubs(:exiftool_installed?).returns(false)
      get status_path

      assert_response :success
      assert_select "h2", text: /Instance\s+ExifTool not installed/
    end

    should "not show the headers added by the proxies" do
      get status_path(format: :json), headers: { "X-Forwarded-For": "1.2.3.4, 10.42.0.1", "X-Real-IP": "1.2.3.4", "Traceparent": "00-0-0-00", "User-Agent": "test" }

      assert_response :success
      assert_equal("test", response.parsed_body.dig("headers", "User-Agent"))
      assert_not(response.parsed_body["headers"].keys.any? { |key| key.match?(/forwarded|real|traceparent/i) })
    end

    should "use the rightmost IP in X-Forwarded-For that isn't a trusted proxy" do
      get status_path(format: :json), headers: { "X-Forwarded-For": "1.2.3.4, 10.42.0.1" }
      assert_equal("1.2.3.4", response.parsed_body["ip"])

      get status_path(format: :json), headers: { "X-Forwarded-For": "5.6.7.8, 1.2.3.4, 192.168.0.1" }
      assert_equal("1.2.3.4", response.parsed_body["ip"])

      get status_path(format: :json), headers: { "X-Forwarded-For": "2001:db8::1, fd00::1" }
      assert_equal("2001:db8::1", response.parsed_body["ip"])
    end

    should "use the leftmost IP in X-Forwarded-For if every IP is a trusted proxy" do
      get status_path(format: :json), headers: { "X-Forwarded-For": "10.0.0.1, 172.16.0.1" }
      assert_equal("10.0.0.1", response.parsed_body["ip"])
    end

    should "work when the parent process isn't visible" do
      Process.stubs(:ppid).returns(0)
      get status_path(format: :json)

      assert_response :success
      assert_nil(response.parsed_body.dig("instance", "instance_uptime"))
    end

    should "work when the database is down" do
      without_database do
        get status_path
        assert_response :success
      end
    end

    context "when Redis is up" do
      setup do
        ServerStatus.any_instance.stubs(:redis_info).returns({ "redis_version" => "7.4.1", "loading" => "0", "used_memory_rss_human" => "12.34M" })
      end

      should "only show regular users the memory used" do
        get_auth status_path, create(:user)

        assert_response :success
        assert_select "h2", text: /Redis\s+Ok/
        assert_select "p", text: "12.34M memory used."
        assert_no_match(/7\.4\.1/, response.body)
      end

      should "show superadmins the details" do
        get_auth status_path, create(:superadmin_user)

        assert_response :success
        assert_select "h2", text: /Redis\s+Ok/
        assert_select "details summary", text: "12.34M memory used."
        assert_select "details td", text: "7.4.1"
      end
    end

    context "when Redis is unreachable" do
      setup do
        Rails.cache.stubs(:redis).returns(Redis.new(url: "redis://127.0.0.1:1"))
      end

      should "show Redis as down in the html response" do
        get_auth status_path, create(:superadmin_user)

        assert_response :success
        assert_select "h2", text: /Redis[[:space:]]+Down/
      end

      should "show Redis as down in the json response" do
        get_auth status_path(format: :json), create(:superadmin_user)

        assert_response :success
        assert_equal(false, response.parsed_body.dig("redis", "up"))
        assert_equal({}, response.parsed_body.dig("redis", "info"))
      end
    end

    context "for migrations" do
      setup do
        @schema_migration = ApplicationRecord.connection_pool.schema_migration
        @last_migration = ApplicationRecord.connection_pool.migration_context.migrations.last

        # Remove migrations from other branches that a local test database may have.
        file_versions = ApplicationRecord.connection_pool.migration_context.migrations.map { |migration| migration.version.to_s }
        (@schema_migration.versions - file_versions).each { |version| @schema_migration.delete_version(version) }
      end

      should "show no migrations when the database matches the code" do
        get status_path(format: :json)

        assert_response :success
        assert_equal([], response.parsed_body.dig("postgres", "pending_migrations"))
        assert_equal([], response.parsed_body.dig("postgres", "unknown_migrations"))
      end

      should "show the migrations that haven't run yet" do
        @schema_migration.delete_version(@last_migration.version.to_s)
        get status_path(format: :json)

        assert_response :success
        assert_equal([{ "version" => @last_migration.version, "name" => @last_migration.name }], response.parsed_body.dig("postgres", "pending_migrations"))
      end

      should "show the migrations that have run but aren't in the code" do
        @schema_migration.create_version("29991231000000")
        get status_path(format: :json)

        assert_response :success
        assert_equal([29_991_231_000_000], response.parsed_body.dig("postgres", "unknown_migrations"))
      end

      should "show no migrations when the database is down" do
        without_database do
          get status_path(format: :json)

          assert_response :success
          assert_nil(response.parsed_body.dig("postgres", "pending_migrations"))
          assert_nil(response.parsed_body.dig("postgres", "unknown_migrations"))
        end
      end
    end

    should "hide sensitive details from non-superadmins" do
      get_auth status_path(format: :json), create(:admin_user)

      assert_response :success
      assert_equal(%w[docker_image_build_date danbooru_version], response.parsed_body["version"].keys)
      assert_equal(%w[up active_connections pending_migrations unknown_migrations], response.parsed_body["postgres"].keys)
      assert_equal(%w[up used_memory], response.parsed_body["redis"].keys)
      assert_not(response.parsed_body["server"].key?("kernel_version"))
    end

    should "show sensitive details to superadmins" do
      get_auth status_path(format: :json), create(:superadmin_user)

      assert_response :success
      assert(response.parsed_body["version"].key?("ruby_version"))
      assert(response.parsed_body["version"].key?("postgres_version"))
      assert(response.parsed_body["postgres"].key?("connection_stats"))
      assert(response.parsed_body["postgres"].key?("error"))
      assert(response.parsed_body["redis"].key?("info"))
      assert(response.parsed_body["server"].key?("kernel_version"))
    end

    should "show connections without a transaction start time to superadmins" do
      # pg_stat_activity can show a connection as active with a NULL xact_start while it's starting or ending a transaction.
      result = ApplicationRecord.connection.select_all("SELECT NULL::interval AS transaction_duration, interval '1.5 seconds' AS query_duration, 'test' AS source, NULL AS wait_event")
      ServerStatus.any_instance.stubs(:active_postgres_connections).returns(result)

      get_auth status_path(format: :json), create(:superadmin_user)

      assert_response :success
      assert_equal([{ "transaction_duration" => nil, "query_duration" => "0:01.500", "source" => "test", "wait_event" => nil }], response.parsed_body.dig("postgres", "connection_stats"))

      get_auth status_path, create(:superadmin_user)
      assert_response :success
    end

    should "hide sensitive details from non-superadmins in the html response" do
      get_auth status_path, create(:admin_user)

      assert_response :success
      assert_select "th", text: "Ruby Version", count: 0
    end

    should "show sensitive details to superadmins in the html response" do
      get_auth status_path, create(:superadmin_user)

      assert_response :success
      assert_select "th", text: "Ruby Version"
    end

    should "not show the database error when the database is down" do
      without_database do
        get status_path
        assert_response :success
        assert_select "#c-status", text: /Error:/, count: 0
      end
    end

    should "be rate limited" do
      user = create(:user)
      Danbooru.config.stubs(:rate_limits_enabled?).returns(true)
      create(:rate_limit, action: "status:show", key: user.cache_key, limited: true)

      get_auth status_path(format: :json), user

      assert_response 429
    end

    should "not be rate limited when the database is down" do
      Danbooru.config.stubs(:rate_limits_enabled?).returns(true)
      RateLimiter.expects(:build).never

      without_database do
        get status_path
        assert_response :success
      end
    end
  end
end
