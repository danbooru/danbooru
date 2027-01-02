# frozen_string_literal: true

# A job that bans or unbans an artist's posts after the artist is banned or unbanned.
class UpdateArtistPostBansJob < ApplicationJob
  retry_on StandardError, wait: :polynomially_longer, attempts: 3

  def job_timeout
    1.hour
  end

  # @rbs artist: Artist -- The artist that was banned or unbanned.
  # @rbs user: User -- The user who banned or unbanned the artist.
  # @rbs name: String -- The artist's name when they were banned or unbanned, in case they're renamed before the job runs.
  # @rbs is_banned: bool -- True to ban the posts, or false to unban them.
  def perform(artist, user, name:, is_banned:)
    posts = Post.anon_tag_match(name).where(is_banned: !is_banned).reorder(nil)

    posts.find_each do |post|
      # Lock the artist for each post, so this stops as soon as the artist is unbanned or banned again.
      artist.with_lock do
        return if artist.is_banned? != is_banned # rubocop:disable Lint/NonLocalExitFromIterator

        is_banned ? post.ban!(user) : post.unban!(user)
      end
    end
  end
end
