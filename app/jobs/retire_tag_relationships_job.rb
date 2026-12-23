# frozen_string_literal: true

# A job that runs weekly to retire inactive aliases and implications. Spawned
# by the cron schedule in config/initializers/good_job.rb.
class RetireTagRelationshipsJob < ApplicationJob
  def perform
    TagRelationshipRetirementService.find_and_retire!
  end
end
