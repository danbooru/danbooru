# frozen_string_literal: true

# A job that runs monthly to demote all inactive approvers. Spawned by
# the cron schedule in config/initializers/good_job.rb.
class PruneApproversJob < ApplicationJob
  def perform
    ApproverPruner.prune!
  end
end
