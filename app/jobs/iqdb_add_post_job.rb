# frozen_string_literal: true

# A job that adds a post to IQDB when a new post is uploaded, or when a post is
# regenerated. Spawned by the {Post} class.
class IqdbAddPostJob < ApplicationJob
  retry_on IqdbClient::UnavailableError, wait: :polynomially_longer, attempts: 10

  def job_timeout
    5.minutes
  end

  def perform(post)
    IqdbClient.new.add_post(post)
  end
end
