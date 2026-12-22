# frozen_string_literal: true

class PostVotePolicy < ApplicationPolicy
  alias_method :post_vote, :record

  def create?
    unbanned? && current_user.is_member? && post_vote.post.visible?(current_user)
  end

  def destroy?
    post_vote.user == current_user || current_user.is_admin?
  end

  def show?
    return true if current_user.is_admin?
    return false if post_vote.is_deleted?

    post_vote.user == current_user || (post_vote.is_positive? && !post_vote.user.enable_private_favorites?)
  end

  def can_see_voter?
    show?
  end

  def rate_limit_for_write(**_options)
    if post_vote.is_positive? && current_user.post_votes.exists?(created_at: ..24.hours.ago)
      { action: "post_votes:write", rate: 60.0 / 1.minute, burst: 20 } # 3600 per hour, 3620 in first hour
    elsif post_vote.is_negative? && current_user.post_votes.exists?(created_at: ..24.hours.ago)
      { action: "post_votes:write", rate: 30.0 / 1.minute, burst: 20 } # 1800 per hour, 1820 in first hour
    elsif post_vote.is_positive?
      { action: "post_votes:write", rate: 8.0 / 1.minute, burst: 10 } # 480 per hour, 490 in first hour
    else # post_vote.is_negative?
      { action: "post_votes:write", rate: 1.0 / 1.minute, burst: 5 } # 60 per hour, 65 in first hour
    end
  end

  def visible(relation)
    if current_user.is_admin?
      relation
    elsif current_user.is_anonymous?
      relation.public_votes
    else
      relation.active.where(user: current_user).or(relation.public_votes)
    end
  end

  def searchable_attributes
    %i[id created_at updated_at score is_deleted user post]
  end

  def api_attributes
    attributes = super
    attributes -= [:user_id] unless can_see_voter?
    attributes
  end
end
