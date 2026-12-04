# frozen_string_literal: true

# A job that runs daily to warn users about API keys that are about to expire or recently expired. Spawned by
# {DanbooruMaintenance}.
class DmailExpiringApiKeysJob < ApplicationJob
  def job_timeout
    1.hour
  end

  def perform
    ApiKey.send_expiration_reminders!
  end
end
