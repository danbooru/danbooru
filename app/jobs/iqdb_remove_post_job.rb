# frozen_string_literal: true

# A job that removes a post from IQDB when it is deleted. Spawned by the {Post}
# class.
class IqdbRemovePostJob < ApplicationJob
  retry_on IqdbClient::UnavailableError, wait: :polynomially_longer, attempts: 10

  def job_timeout
    5.minutes
  end

  def perform(post_id)
    IqdbClient.new.remove(post_id)
  end
end
