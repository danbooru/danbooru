# frozen_string_literal: true

class PostVotePolicy < ApplicationPolicy
  def create?
    unbanned? && user.is_member? && record.post.visible?(user)
  end

  def destroy?
    record.user == user || user.is_admin?
  end

  def show?
    return true if user.is_admin?
    return false if record.is_deleted?

    record.user == user || (record.is_positive? && !record.user.enable_private_favorites?)
  end

  def can_see_voter?
    show?
  end

  def rate_limit_for_write(**_options)
    if record.is_positive? && user.post_votes.exists?(created_at: ..24.hours.ago)
      { action: "post_votes:write", rate: 60.0 / 1.minute, burst: 20 } # 3600 per hour, 3620 in first hour
    elsif record.is_negative? && user.post_votes.exists?(created_at: ..24.hours.ago)
      { action: "post_votes:write", rate: 30.0 / 1.minute, burst: 20 } # 1800 per hour, 1820 in first hour
    elsif record.is_positive?
      { action: "post_votes:write", rate: 8.0 / 1.minute, burst: 10 } # 480 per hour, 490 in first hour
    else # record.is_negative?
      { action: "post_votes:write", rate: 1.0 / 1.minute, burst: 5 } # 60 per hour, 65 in first hour
    end
  end

  #: (PostVote::ActiveRecord_Relation relation) -> PostVote::ActiveRecord_Relation
  def visible(relation)
    if user.is_admin?
      relation
    elsif user.is_anonymous?
      relation.public_votes
    else
      relation.active.where(user: user).or(relation.public_votes)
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
