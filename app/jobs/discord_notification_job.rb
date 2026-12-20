# frozen_string_literal: true

# A job that sends notifications about new forum posts to Discord. Spawned by
# the {ForumPost} class when a new forum post is created.
class DiscordNotificationJob < ApplicationJob
  # Retry for a little over an hour.
  retry_on DiscordWebhookService::TemporaryError, wait: :polynomially_longer, attempts: 8

  def job_timeout
    5.minutes
  end

  def perform(forum_post:)
    forum_post.send_discord_notification
  end
end
