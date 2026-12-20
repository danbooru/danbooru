# frozen_string_literal: true

# A job that applies a bulk update request after it is approved.
#
# @see {BulkUpdateRequest::Processor}
# @see {BulkUpdateRequest}
class ProcessBulkUpdateRequestJob < ApplicationJob
  def job_timeout
    12.hours
  end

  def perform(bulk_update_request)
    bulk_update_request.processor.process!
  end
end
