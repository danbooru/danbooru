# frozen_string_literal: true

# A job that runs daily to remove old post disapprovals. Spawned by
# the cron schedule in config/initializers/good_job.rb.
class PrunePostDisapprovalsJob < ApplicationJob
  def perform
    PostDisapproval.prune!
  end
end
