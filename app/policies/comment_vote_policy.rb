# frozen_string_literal: true

class CommentVotePolicy < ApplicationPolicy
  alias_method :comment_vote, :record

  def create?
    unbanned? && !comment_vote.comment.is_deleted? && comment_vote.comment.post.visible?(current_user)
  end

  def destroy?
    !comment_vote.is_deleted? && (comment_vote.user_id == current_user.id || current_user.is_admin?)
  end

  def show?
    can_see_votes? || comment_vote.user == current_user
  end

  def can_see_votes?
    current_user.is_moderator?
  end

  def rate_limit_for_write(**_options)
    if current_user.comment_votes.exists?(created_at: ..24.hours.ago)
      { action: "comment_votes:write", rate: 8.0 / 1.minute, burst: 60 } # 480 per hour, 540 in first hour
    else
      { action: "comment_votes:write", rate: 1.0 / 1.minute, burst: 30 } # 60 per hour, 90 in first hour
    end
  end

  def visible(relation)
    if current_user.is_moderator?
      relation
    elsif current_user.is_anonymous?
      relation.none
    else
      relation.where(user: current_user)
    end
  end

  def searchable_attributes
    %i[id created_at updated_at score is_deleted comment user]
  end
end
