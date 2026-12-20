# frozen_string_literal: true

# A job that runs daily to redact the personal info of old DMCA requests. Spawned by {DanbooruMaintenance}.
class PruneDmcaRequestsJob < ApplicationJob
  queue_with_priority 10

  def perform
    DmcaRequest.prune!
  end

  def job_timeout
    5.minutes
  end
end
