require "test_helper"

class QueueMissedCronJobsJobTest < ActiveJob::TestCase
  # Queue jobs in the good_jobs table like in production, so the cron runs that were already queued are recorded.
  def queue_adapter_for_test
    GoodJob::Adapter.new(execution_mode: :external)
  end

  def cron_runs(key)
    GoodJob::Job.where(cron_key: key).order(:cron_at).pluck(:cron_at)
  end

  context "QueueMissedCronJobsJob" do
    should "queue a missed run once" do
      create(:good_job, job: PrunePostsJob.new, cron_key: "prune_posts", cron_at: Time.utc(2026, 1, 15, 11))
      metric = ApplicationMetrics[:rails_cron_missed_runs_total][cron_key: "prune_posts"]

      assert_difference(-> { metric.value }, 1) do
        travel_to(Time.utc(2026, 1, 15, 12, 10)) do
          QueueMissedCronJobsJob.perform_now
          QueueMissedCronJobsJob.perform_now
        end
      end

      assert_equal([Time.utc(2026, 1, 15, 11), Time.utc(2026, 1, 15, 12)], cron_runs("prune_posts"))
    end

    should "not queue a run that was already queued" do
      create(:good_job, job: PrunePostsJob.new, cron_key: "prune_posts", cron_at: Time.utc(2026, 1, 15, 12))

      travel_to(Time.utc(2026, 1, 15, 12, 10)) { QueueMissedCronJobsJob.perform_now }

      assert_equal([Time.utc(2026, 1, 15, 12)], cron_runs("prune_posts"))
    end

    should "not queue runs that were due more than 30 minutes ago" do
      travel_to(Time.utc(2026, 1, 15, 12, 40)) { QueueMissedCronJobsJob.perform_now }
      assert_equal([], cron_runs("prune_posts"))
    end

    should "hold the runs of disabled jobs until they're enabled again" do
      GoodJob::CronEntry.find(:prune_posts).disable
      travel_to(Time.utc(2026, 1, 15, 12, 10)) { QueueMissedCronJobsJob.perform_now }
      assert_equal([], cron_runs("prune_posts"))

      GoodJob::CronEntry.find(:prune_posts).enable
      travel_to(Time.utc(2026, 1, 15, 12, 20)) { QueueMissedCronJobsJob.perform_now }
      assert_equal([Time.utc(2026, 1, 15, 12)], cron_runs("prune_posts"))
    end

    should "not queue itself" do
      travel_to(Time.utc(2026, 1, 15, 12, 10)) { QueueMissedCronJobsJob.perform_now }
      assert_equal([], cron_runs("queue_missed_cron_jobs"))
    end
  end
end
