# frozen_string_literal: true

# A job that runs daily to delete API keys that expired more than a month ago. Spawned by {DanbooruMaintenance}.
class PruneApiKeysJob < ApplicationJob
  def job_timeout
    1.hour
  end

  def perform
    ApiKey.prune!
  end
end
