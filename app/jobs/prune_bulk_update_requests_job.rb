# frozen_string_literal: true

# A job that runs daily to reject expired bulk update requests. Spawned by
# the cron schedule in config/initializers/good_job.rb.
class PruneBulkUpdateRequestsJob < ApplicationJob
  def perform
    BulkUpdateRequest::Pruner.warn_old
    BulkUpdateRequest::Pruner.reject_expired
  end
end
