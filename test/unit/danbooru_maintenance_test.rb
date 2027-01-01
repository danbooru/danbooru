require "test_helper"

class DanbooruMaintenanceTest < ActiveSupport::TestCase
  context "hourly maintenance" do
    should "run without errors" do
      assert_nothing_raised do
        DanbooruMaintenance.hourly
        perform_enqueued_jobs
      end
    end

    should "log errors" do
      assert_raise(RuntimeError) do
        PrunePostsJob.stubs(:perform_later).raises(RuntimeError)
        DanbooruLogger.expects(:log)

        DanbooruMaintenance.hourly
        perform_enqueued_jobs
      end
    end
  end

  context "daily maintenance" do
    should "run without errors" do
      assert_nothing_raised do
        DanbooruMaintenance.daily
        perform_enqueued_jobs
      end
    end

    should "run at midnight in the app's time zone" do
      event = Clockwork.manager.instance_variable_get(:@events).find { |event| event.to_s == "daily" }
      event.instance_variable_set(:@last, nil)

      assert_equal(false, event.run_now?(Time.utc(2026, 1, 15)))
      assert_equal(true, event.run_now?(Time.utc(2026, 1, 15, 5)))
    end

    should "run the day after daylight saving time starts, when it's only been 23 hours since the last run" do
      event = Clockwork.manager.instance_variable_get(:@events).find { |event| event.to_s == "daily" }
      event.instance_variable_set(:@last, Time.utc(2026, 3, 8, 5).in_time_zone(Rails.configuration.time_zone))

      assert_equal(true, event.run_now?(Time.utc(2026, 3, 9, 4)))
    end
  end

  context "weekly maintenance" do
    should "run without errors" do
      assert_nothing_raised do
        DanbooruMaintenance.weekly
        perform_enqueued_jobs
      end
    end

    should "run the Sunday after daylight saving time starts, when it's an hour less than a week since the last run" do
      event = Clockwork.manager.instance_variable_get(:@events).find { |event| event.to_s == "weekly" }
      event.instance_variable_set(:@last, Time.utc(2026, 3, 8, 5).in_time_zone(Rails.configuration.time_zone))

      assert_equal(false, event.run_now?(Time.utc(2026, 3, 14, 4)))
      assert_equal(true, event.run_now?(Time.utc(2026, 3, 15, 4)))
    end
  end

  context "monthly maintenance" do
    should "run without errors" do
      assert_nothing_raised do
        DanbooruMaintenance.monthly
        perform_enqueued_jobs
      end
    end

    # `every(1.month, ...)` doesn't anchor to the first of the month; it fires
    # `period` after the job's last run, so a cron container restart resets
    # that and can trigger the job on any day.
    # @see https://github.com/danbooru/danbooru/issues/5435
    context "the monthly cron job" do
      setup do
        @event = Clockwork.manager.instance_variable_get(:@events).find { |event| event.to_s == "monthly" }
        @event.instance_variable_set(:@last, nil) # simulate the cron container restarting
      end

      should "not run on a day other than the first of the month" do
        assert_equal(false, @event.run_now?(Time.utc(2026, 1, 15, 5)))
      end

      should "run at midnight on the first of the month in the app's time zone" do
        assert_equal(false, @event.run_now?(Time.utc(2026, 1, 1)))
        assert_equal(true, @event.run_now?(Time.utc(2026, 1, 1, 5)))
      end
    end
  end
end
