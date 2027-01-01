require "test_helper"

class PruneRateLimitsJobTest < ActiveJob::TestCase
  context "PruneRateLimitsJob" do
    should "prune all stale rate limits" do
      travel_to(3.hours.ago) { create(:rate_limit) }

      assert_equal(1, RateLimit.count)
      PruneRateLimitsJob.perform_now
      assert_equal(0, RateLimit.count)
    end

    should "not reset rate limits that take more than an hour to refill" do
      freeze_time
      create(:rate_limit, action: "write", key: "users/1", points: 0)

      travel 90.minutes
      PruneRateLimitsJob.perform_now

      limiter = RateLimiter.new("write", ["users/1"], rate: 1.0 / 10.minutes, burst: 10, cost: 10, enabled: true)
      assert_equal(true, limiter.limited?)
    end
  end
end
