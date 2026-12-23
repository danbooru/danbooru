# frozen_string_literal: true

# A job that runs hourly to delete old finished jobs. Spawned by the cron schedule in
# config/initializers/good_job.rb.
class PruneJobsJob < ApplicationJob
  def perform
    BackgroundJob.prune!
  end
end
