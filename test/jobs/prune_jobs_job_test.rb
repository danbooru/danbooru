require "test_helper"

class PruneJobsJobTest < ActiveJob::TestCase
  context "PruneJobsJob" do
    should "delete old finished and discarded jobs along with their executions" do
      finished_job = create(:good_job, created_at: 4.days.ago, finished_at: 4.days.ago)
      discarded_job = create(:good_job, created_at: 4.days.ago, finished_at: 4.days.ago, error: "RuntimeError: failed")
      execution = GoodJob::Execution.create!(active_job_id: finished_job.active_job_id, created_at: 4.days.ago, finished_at: 4.days.ago)

      PruneJobsJob.perform_now

      assert_equal(false, GoodJob::Job.exists?(finished_job.id))
      assert_equal(false, GoodJob::Job.exists?(discarded_job.id))
      assert_equal(false, GoodJob::Execution.exists?(execution.id))
    end

    should "not delete recently finished jobs or unfinished jobs" do
      finished_job = create(:good_job, created_at: 4.days.ago, finished_at: 1.day.ago)
      queued_job = create(:good_job, created_at: 4.days.ago, scheduled_at: 4.days.ago)
      scheduled_job = create(:good_job, created_at: 4.days.ago, scheduled_at: 1.day.from_now)
      running_job = create(:good_job, created_at: 4.days.ago, performed_at: 4.days.ago)

      PruneJobsJob.perform_now

      assert_equal(true, GoodJob::Job.exists?(finished_job.id))
      assert_equal(true, GoodJob::Job.exists?(queued_job.id))
      assert_equal(true, GoodJob::Job.exists?(scheduled_job.id))
      assert_equal(true, GoodJob::Job.exists?(running_job.id))
    end
  end
end
