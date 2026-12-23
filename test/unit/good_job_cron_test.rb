require "test_helper"

class GoodJobCronTest < ActiveSupport::TestCase
  def cron_entry(key)
    GoodJob::CronEntry.find(key)
  end

  context "GoodJob cron" do
    should "have valid cron entries" do
      GoodJob.configuration.cron_entries.each do |entry|
        assert(entry.valid?, "#{entry.key}: #{entry.errors.full_messages.join(", ")}")
      end
    end

    should "run every cron job without errors" do
      assert_nothing_raised do
        GoodJob.configuration.cron_entries.each(&:enqueue)
        perform_enqueued_jobs
      end
    end

    should "run hourly jobs at the start of every hour" do
      assert_equal([Time.utc(2026, 1, 15, 5), Time.utc(2026, 1, 15, 6)], cron_entry(:prune_posts).within(Time.utc(2026, 1, 15, 4, 30)..Time.utc(2026, 1, 15, 6, 30)))
    end

    should "run daily jobs at midnight in the app's time zone" do
      assert_equal([Time.utc(2026, 1, 15, 5)], cron_entry(:prune_post_disapprovals).within(Time.utc(2026, 1, 15)..Time.utc(2026, 1, 16)))
    end

    should "run daily jobs at midnight on the days daylight saving time starts and ends" do
      assert_equal([Time.utc(2026, 3, 8, 5), Time.utc(2026, 3, 9, 4)], cron_entry(:prune_post_disapprovals).within(Time.utc(2026, 3, 8)..Time.utc(2026, 3, 10)))
      assert_equal([Time.utc(2026, 11, 1, 4), Time.utc(2026, 11, 2, 5)], cron_entry(:prune_post_disapprovals).within(Time.utc(2026, 11, 1)..Time.utc(2026, 11, 3)))
    end

    should "run weekly jobs at midnight on Sunday in the app's time zone" do
      assert_equal([Time.utc(2026, 1, 18, 5), Time.utc(2026, 1, 25, 5)], cron_entry(:retire_tag_relationships).within(Time.utc(2026, 1, 12)..Time.utc(2026, 1, 26)))
    end

    # @see https://github.com/danbooru/danbooru/issues/5435
    should "run monthly jobs at midnight on the first of the month in the app's time zone" do
      assert_equal([Time.utc(2026, 1, 1, 5), Time.utc(2026, 2, 1, 5)], cron_entry(:prune_approvers).within(Time.utc(2026, 1, 1)..Time.utc(2026, 2, 15)))
    end
  end
end
