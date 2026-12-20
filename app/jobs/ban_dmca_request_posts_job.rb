# frozen_string_literal: true

# A job that bans the posts listed in a DMCA request.
class BanDmcaRequestPostsJob < ApplicationJob
  retry_on StandardError, wait: :polynomially_longer, attempts: 3

  def job_timeout
    5.minutes
  end

  # @rbs dmca_request: DmcaRequest -- The DMCA request.
  # @rbs user: User -- The user banning the posts.
  def perform(dmca_request, user)
    return if dmca_request.rejected?

    dmca_request.unbanned_posts.find_each { |post| post.ban!(user) }
  end
end
