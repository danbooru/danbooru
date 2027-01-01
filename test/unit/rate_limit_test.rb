require "test_helper"

class RateLimitTest < ActiveSupport::TestCase
  context "RateLimit: " do
    setup do
      Danbooru.config.stubs(:rate_limits_enabled?).returns(true)
    end

    context "#limit! method" do
      should "create a new rate limit object if none exists, or update it if it already exists" do
        assert_difference(-> { RateLimit.uncached { RateLimit.count } }) do
          RateLimiter.new("write", ["users/1"]).limited?
        end

        assert_no_difference(-> { RateLimit.uncached { RateLimit.count } }) do
          RateLimiter.new("write", ["users/1"]).limited?
        end

        assert_difference(-> { RateLimit.uncached { RateLimit.count } }) do
          RateLimiter.new("write", ["users/1", "ip/1.2.3.4"]).limited?
        end

        assert_no_difference(-> { RateLimit.uncached { RateLimit.count } }) do
          RateLimiter.new("write", ["users/1", "ip/1.2.3.4"]).limited?
        end
      end

      should "include the cost of the first action when initializing the limit" do
        limiter = RateLimiter.new("write", ["users/1"], burst: 10, cost: 1)
        assert_equal(9, limiter.rate_limits.first.points)
      end

      should "be limited if the first action costs more than the burst limit" do
        limiter = RateLimiter.new("write", ["users/1"], burst: 20, cost: 21, minimum_points: -0.1)
        assert_equal(true, limiter.limited?)
        assert_equal(-0.1, limiter.rate_limits.first.points)

        limiter = RateLimiter.new("write", ["users/2"], burst: 20, cost: 20, minimum_points: -0.1)
        assert_equal(false, limiter.limited?)
        assert_equal(0, limiter.rate_limits.first.points)
      end

      should "be limited and penalize the caller 1 second if the point count is negative" do
        freeze_time
        create(:rate_limit, action: "write", key: "users/1", points: -1)
        limiter = RateLimiter.new("write", ["users/1"], cost: 1)

        assert_equal(true, limiter.limited?)
        assert_equal(-2, limiter.rate_limits.first.points)
      end

      should "be limited if the caller didn't have enough points before the action" do
        freeze_time
        create(:rate_limit, action: "write", key: "users/1", points: 0.01)
        limiter = RateLimiter.new("write", ["users/1"], cost: 1)

        assert_equal(true, limiter.limited?)
        assert_equal(-0.99, limiter.rate_limits.first.points)
      end

      should "only penalize the caller 1 second if they were limited while waiting for a slow limit to refill" do
        freeze_time
        create(:rate_limit, action: "write", key: "users/1", points: 0)
        assert_equal(true, RateLimiter.new("write", ["users/1"], rate: 1.0 / 5.minutes, burst: 10).limited?)

        travel 4.minutes
        assert_equal(true, RateLimiter.new("write", ["users/1"], rate: 1.0 / 5.minutes, burst: 10).limited?)

        travel 65.seconds
        assert_equal(false, RateLimiter.new("write", ["users/1"], rate: 1.0 / 5.minutes, burst: 10).limited?)
      end

      should "not penalize the caller more than the cost of the action if they were limited on a fast limit" do
        freeze_time
        create(:rate_limit, action: "write", key: "users/1", points: 0.5)
        assert_equal(true, RateLimiter.new("write", ["users/1"], cost: 1, rate: 4, burst: 200).limited?)

        travel 1.second
        assert_equal(false, RateLimiter.new("write", ["users/1"], cost: 1, rate: 4, burst: 200).limited?)
      end

      should "not charge the caller's other keys the full cost if only one key is limited" do
        freeze_time
        create(:rate_limit, action: "write", key: "users/1", points: 1)
        create(:rate_limit, action: "write", key: "ip/1.2.3.4", points: 0)

        assert_equal(true, RateLimiter.new("write", ["users/1", "ip/1.2.3.4"], rate: 1.0 / 5.minutes, burst: 10).limited?)
        assert_equal(true, RateLimiter.new("write", ["ip/1.2.3.4", "users/1"], rate: 1.0 / 5.minutes, burst: 10).limited?)

        travel 2.seconds
        assert_equal(false, RateLimiter.new("write", ["users/1"], rate: 1.0 / 5.minutes, burst: 10).limited?)
      end

      should "not charge a new key the full cost if another key is limited" do
        freeze_time
        create(:rate_limit, action: "write", key: "ip/1.2.3.4", points: 0)

        assert_equal(true, RateLimiter.new("write", ["users/1", "ip/1.2.3.4"], rate: 1.0 / 5.minutes, burst: 1).limited?)

        travel 1.second
        assert_equal(false, RateLimiter.new("write", ["users/1"], rate: 1.0 / 5.minutes, burst: 1).limited?)
      end

      should "charge every key the full cost if none are limited" do
        freeze_time
        create(:rate_limit, action: "write", key: "users/1", points: 5)
        create(:rate_limit, action: "write", key: "ip/1.2.3.4", points: 1)
        limiter = RateLimiter.new("write", ["users/1", "ip/1.2.3.4", "session/1"], rate: 1.0 / 5.minutes, burst: 10)

        assert_equal(false, limiter.limited?)
        assert_equal({ "users/1" => 4, "ip/1.2.3.4" => 0, "session/1" => 9 }, limiter.rate_limits.to_h { |limit| [limit.key, limit.points] })
      end

      should "ignore the same key's limits on other actions" do
        freeze_time
        create(:rate_limit, action: "read", key: "ip/1.2.3.4", points: 0)
        limiter = RateLimiter.new("write", ["users/1", "ip/1.2.3.4"], rate: 1.0 / 5.minutes, burst: 10)

        assert_equal(false, limiter.limited?)
        assert_equal([9, 9], limiter.rate_limits.map(&:points))
      end

      should "not go below the minimum number of points" do
        freeze_time
        create(:rate_limit, action: "write", key: "users/1", points: -29.5)
        limiter = RateLimiter.new("write", ["users/1"], cost: 1, rate: 1)

        assert_equal(true, limiter.limited?)
        assert_equal(-30, limiter.rate_limits.first.points)
      end

      should "refill the points at the correct rate" do
        freeze_time
        create(:rate_limit, action: "write", key: "users/1", points: -2)

        limiter = RateLimiter.new("write", ["users/1"], cost: 1, rate: 1, burst: 10)
        assert_equal(true, limiter.limited?)
        assert_equal(-3, limiter.rate_limits.first.points)

        travel 1.second
        limiter = RateLimiter.new("write", ["users/1"], cost: 1, rate: 1, burst: 10)
        assert_equal(true, limiter.limited?)
        assert_equal(-3, limiter.rate_limits.first.points)

        travel 5.seconds
        limiter = RateLimiter.new("write", ["users/1"], cost: 1, rate: 1, burst: 10)
        assert_equal(false, limiter.limited?)
        assert_equal(1, limiter.rate_limits.first.points)

        travel 60.seconds
        limiter = RateLimiter.new("write", ["users/1"], cost: 1, rate: 1, burst: 10)
        assert_equal(false, limiter.limited?)
        assert_equal(9, limiter.rate_limits.first.points)
      end
    end
  end
end
