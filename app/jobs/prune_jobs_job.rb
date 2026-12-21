# frozen_string_literal: true

# A job that runs hourly to delete old finished jobs. Spawned by {DanbooruMaintenance}.
class PruneJobsJob < ApplicationJob
  def perform
    BackgroundJob.prune!
  end
end
