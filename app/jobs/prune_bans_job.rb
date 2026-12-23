# frozen_string_literal: true

# A job that runs hourly to remove expired bans. Spawned by
# the cron schedule in config/initializers/good_job.rb.
class PruneBansJob < ApplicationJob
  def perform
    Ban.prune!
  end
end
