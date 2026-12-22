# frozen_string_literal: true

class ForumPostVotePolicy < ApplicationPolicy
  alias_method :forum_post_vote, :record

  def create?
    unbanned? && policy(forum_post_vote.forum_post).votable?
  end

  def destroy?
    unbanned? && forum_post_vote.creator_id == current_user.id && policy(forum_post_vote.forum_post).votable?
  end

  def rate_limit_for_write(**_options)
    if current_user.forum_post_votes.exists?(created_at: ..24.hours.ago)
      { action: "forum_post_votes:write", rate: 4.0 / 1.minute, burst: 20 } # 240 per hour, 260 in first hour
    else
      { action: "forum_post_votes:write", rate: 1.0 / 1.minute, burst: 10 } # 60 per hour, 70 in first hour
    end
  end

  def permitted_attributes
    [:score]
  end

  def visible(relation)
    relation.where(forum_post: ForumPost.visible(current_user))
  end

  def searchable_attributes
    %i[id created_at updated_at score creator forum_post]
  end
end
