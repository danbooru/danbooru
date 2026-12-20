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
    should "queue the latest missed run of a job once, however many runs it missed" do
      create(:good_job, job: PrunePostsJob.new, cron_key: "prune_posts", cron_at: Time.utc(2026, 1, 15, 9))
      metric = ApplicationMetrics[:rails_cron_missed_runs_total][cron_key: "prune_posts"]

      assert_difference(-> { metric.value }, 1) do
        travel_to(Time.utc(2026, 1, 15, 12, 30)) do
          QueueMissedCronJobsJob.perform_now
          QueueMissedCronJobsJob.perform_now
        end
      end

      assert_equal([Time.utc(2026, 1, 15, 9), Time.utc(2026, 1, 15, 12)], cron_runs("prune_posts"))
    end

    should "not queue a run that was already queued" do
      create(:good_job, job: PrunePostsJob.new, cron_key: "prune_posts", cron_at: Time.utc(2026, 1, 15, 12))

      travel_to(Time.utc(2026, 1, 15, 12, 10)) { QueueMissedCronJobsJob.perform_now }

      assert_equal([Time.utc(2026, 1, 15, 12)], cron_runs("prune_posts"))
    end

    should "queue a missed run of a job that has never run, if it was due in the last day" do
      travel_to(Time.utc(2026, 1, 1, 12)) { QueueMissedCronJobsJob.perform_now }
      assert_equal([Time.utc(2026, 1, 1, 5)], cron_runs("prune_approvers"))
    end

    should "not queue runs that were due more than a day ago" do
      travel_to(Time.utc(2026, 1, 2, 6)) { QueueMissedCronJobsJob.perform_now }
      assert_equal([], cron_runs("prune_approvers"))
    end

    should "not queue runs that were due more than a day ago, even if the job ran before them" do
      create(:good_job, job: PruneApproversJob.new, cron_key: "prune_approvers", cron_at: Time.utc(2025, 12, 1, 5))

      travel_to(Time.utc(2026, 1, 2, 6)) { QueueMissedCronJobsJob.perform_now }

      assert_equal([Time.utc(2025, 12, 1, 5)], cron_runs("prune_approvers"))
    end

    should "hold the runs of disabled jobs until they're enabled again" do
      GoodJob::CronEntry.find(:prune_post_disapprovals).disable
      travel_to(Time.utc(2026, 1, 15, 5, 10)) { QueueMissedCronJobsJob.perform_now }
      assert_equal([], cron_runs("prune_post_disapprovals"))

      GoodJob::CronEntry.find(:prune_post_disapprovals).enable
      travel_to(Time.utc(2026, 1, 15, 17)) { QueueMissedCronJobsJob.perform_now }
      assert_equal([Time.utc(2026, 1, 15, 5)], cron_runs("prune_post_disapprovals"))
    end

    should "not queue itself" do
      travel_to(Time.utc(2026, 1, 15, 12, 10)) { QueueMissedCronJobsJob.perform_now }
      assert_equal([], cron_runs("queue_missed_cron_jobs"))
    end
  end
end
