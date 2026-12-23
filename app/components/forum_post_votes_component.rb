# frozen_string_literal: true

# This component represents the votes on a bulk update request's forum post, and the buttons for voting on it.
class ForumPostVotesComponent < ApplicationComponent
  attr_reader :forum_post, :current_user

  delegate :meh_icon, to: :helpers

  #: (forum_post: ForumPost, current_user: User) -> void
  def initialize(forum_post:, current_user:)
    super
    @forum_post = forum_post
    @current_user = current_user
  end

  #: () -> bool
  def render?
    can_vote? || votes.present?
  end

  #: () -> bool
  def can_vote?
    policy(forum_post).votable?
  end

  # The current user's vote comes first, followed by upvotes, mehs, and downvotes.
  #: () -> Array[ForumPostVote]
  def votes
    own_votes, other_votes = forum_post.votes.partition { |vote| own_vote?(vote) }
    own_votes + other_votes.sort_by { |vote| [-vote.score, vote.id] }
  end

  #: () -> bool
  def voted?
    forum_post.votes.any? { |vote| own_vote?(vote) }
  end

  #: (ForumPostVote vote) -> bool
  def own_vote?(vote)
    vote.creator_id == current_user.id
  end

  #: (ForumPostVote vote) -> String
  def vote_icon(vote)
    case vote.vote_type
    when "up"
      upvote_icon
    when "down"
      downvote_icon
    else
      meh_icon
    end
  end

  #: (ForumPostVote vote) -> String
  def vote_color(vote)
    case vote.vote_type
    when "up"
      "chip-green"
    when "down"
      "chip-red"
    else
      "chip-yellow"
    end
  end
end
