# frozen_string_literal: true

# A job that queues the cron jobs that were due but weren't queued, like when the database was down, every job worker
# was restarting, or the job was disabled. Only the latest missed run of each job is queued, however many it missed.
#
# @see config/initializers/good_job.rb
class QueueMissedCronJobsJob < ApplicationJob
  def job_timeout
    1.minute
  end

  def perform
    GoodJob.configuration.cron_entries.each do |entry|
      next if entry.job_class == self.class.name || !entry.enabled?

      # Look back only 30 minutes for now. Clockwork queued jobs without a cron key, so on the first deploy `last_job_at`
      # is nil, and a longer lookback would run again the jobs that clockwork already ran.
      missed_at = entry.within([entry.last_job_at, 30.minutes.ago].compact.max..Time.current).last
      next if missed_at.nil? || !entry.enqueue(missed_at)

      DanbooruLogger.info("Queued missed cron run #{entry.key} at #{missed_at}")
      ApplicationMetrics[:rails_cron_missed_runs_total][cron_key: entry.key.to_s].increment
    end
  end
end
