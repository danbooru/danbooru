require "test_helper"

class HealthControllerTest < ActionDispatch::IntegrationTest
  context "The health controller" do
    context "/up action" do
      should "render" do
        get rails_health_check_path

        assert_response 204
        assert_nil(response.headers["Content-Security-Policy"])
      end

      should "work when the request has no remote address" do
        get rails_health_check_path, env: { "REMOTE_ADDR" => "" }

        assert_response 204
      end

      should "return 400 for a page param that isn't a string or integer" do
        get rails_health_check_path(page: [1])

        assert_response 400
      end
    end

    context "/up/postgres action" do
      should "return 204 if Postgres is up" do
        get "/up/postgres"

        assert_response 204
      end

      should "return 503 if Postgres is down" do
        without_database do
          get "/up/postgres"

          assert_response 503
        end
      end
    end

    context "/up/redis action" do
      should "return 204 if Redis is up" do
        Rails.cache.stubs(:redis).returns(MockRedis.new)
        get "/up/redis"

        assert_response 204
      end

      should "return 503 if Redis is down" do
        get "/up/redis"

        assert_response 503
      end

      should "return 503 if Redis is unreachable" do
        Rails.cache.stubs(:redis).returns(Redis.new(url: "redis://127.0.0.1:1"))
        get "/up/redis"

        assert_response 503
      end

      should "return 503 if all Redis connections are busy" do
        redis = mock
        redis.stubs(:with).raises(ConnectionPool::TimeoutError)
        Rails.cache.stubs(:redis).returns(redis)
        get "/up/redis"

        assert_response 503
      end

      should "return 503 if Redis is still loading its dataset" do
        redis = MockRedis.new
        redis.stubs(:info).with("all").returns({ "redis_version" => "8.0.0", "loading" => "1" })
        Rails.cache.stubs(:redis).returns(redis)
        get "/up/redis"

        assert_response 503
      end

      should "return 204 if Dragonfly is up" do
        redis = MockRedis.new
        redis.stubs(:info).with("all").returns({ "redis_version" => "7.4.0", "dragonfly_version" => "df-v2.1", "loading" => "0" })
        Rails.cache.stubs(:redis).returns(redis)
        get "/up/redis"

        assert_response 204
      end

      should "return 503 if Dragonfly is still loading its dataset" do
        redis = MockRedis.new
        redis.stubs(:info).with("all").returns({ "redis_version" => "7.4.0", "dragonfly_version" => "df-v2.1", "loading" => "1" })
        Rails.cache.stubs(:redis).returns(redis)
        get "/up/redis"

        assert_response 503
      end
    end
  end
end
