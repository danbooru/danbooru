require "test_helper"

class PruneApiKeysJobTest < ActiveJob::TestCase
  context "PruneApiKeysJob" do
    should "delete keys that expired more than a month ago" do
      expired = create(:api_key, expires_at: 2.months.ago)
      unused = create(:api_key, created_at: 2.months.ago)
      recently_expired = create(:api_key, expires_at: 1.week.ago)
      recently_unused = create(:api_key, created_at: 2.weeks.ago)
      inactive = create(:api_key, created_at: 3.years.ago, last_used_at: 14.months.ago)
      recently_inactive = create(:api_key, created_at: 3.years.ago, last_used_at: 12.months.ago - 1.week)
      used = create(:api_key, created_at: 3.years.ago, last_used_at: 1.month.ago)

      # Deploying this deletes a lot of old keys at once, so it must not send a dmail for each one.
      assert_no_difference("Dmail.count") do
        PruneApiKeysJob.perform_now
      end

      assert_equal(false, ApiKey.exists?(expired.id))
      assert_equal(false, ApiKey.exists?(unused.id))
      assert_equal(false, ApiKey.exists?(inactive.id))
      assert_equal(true, ApiKey.exists?(recently_inactive.id))
      assert_equal(true, ApiKey.exists?(recently_expired.id))
      assert_equal(true, ApiKey.exists?(recently_unused.id))
      assert_equal(true, ApiKey.exists?(used.id))
    end
  end
end
