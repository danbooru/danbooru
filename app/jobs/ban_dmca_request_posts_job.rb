# frozen_string_literal: true

# A job that bans the posts listed in a DMCA request after the request is marked as handled.
class BanDmcaRequestPostsJob < ApplicationJob
  retry_on StandardError, wait: :polynomially_longer, attempts: 3

  def job_timeout
    1.hour
  end

  # @param dmca_request [DmcaRequest] The handled DMCA request.
  # @param user [User] The user who handled the request.
  def perform(dmca_request, user)
    return unless dmca_request.handled?

    dmca_request.unbanned_posts.find_each { |post| post.ban!(user) }
  end
end
