# frozen_string_literal: true

# A job that permanently deletes a post.
#
# @see {Post#expunge_later!}
class ExpungePostJob < ApplicationJob
  # Expunges run before everything else, including uploads.
  queue_with_priority(-30)

  # Keep retrying on failure (e.g. storage or network errors), but stop if the post was already expunged by another job.
  retry_on StandardError, wait: :polynomially_longer, attempts: 10
  discard_on ActiveJob::DeserializationError

  def job_timeout
    5.minutes
  end

  def perform(post:, user:)
    CurrentUser.scoped(user) do
      post.expunge!(user)
    end
  rescue ActiveRecord::RecordNotFound
    raise if Post.exists?(post.id)
  end
end
