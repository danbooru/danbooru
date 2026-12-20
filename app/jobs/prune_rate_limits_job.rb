# frozen_string_literal: true

# A job that runs hourly to delete all state rate limit objects from the
# database. Spawned by the cron schedule in config/initializers/good_job.rb.
class PruneRateLimitsJob < ApplicationJob
  def perform
    RateLimit.prune!
  end
end
