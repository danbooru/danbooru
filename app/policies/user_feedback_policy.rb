# frozen_string_literal: true

class UserFeedbackPolicy < ApplicationPolicy
  alias_method :user_feedback, :record

  def create?
    unbanned? && current_user.is_gold? && user_feedback.user_id != current_user.id
  end

  def update?
    create? && (current_user.is_moderator? || (user_feedback.creator_id == current_user.id && !user_feedback.is_deleted?))
  end

  def show?
    !user_feedback.is_deleted? || can_view_deleted?
  end

  def can_view_deleted?
    current_user.is_moderator?
  end

  def can_see_updater_notice?
    current_user.is_moderator?
  end

  def rate_limit_for_write(**_options)
    if current_user.is_moderator?
      { action: "user_feedbacks:write", rate: 1.0 / 1.minute, burst: 60 } # 60 per hour, 120 in first hour
    else
      { action: "user_feedbacks:write", rate: 1.0 / 1.minute, burst: 5 } # 60 per hour, 65 in first hour
    end
  end

  def permitted_attributes_for_create
    [:body, :category, :user_id, :user_name]
  end

  def permitted_attributes_for_update
    [:body, :category, :is_deleted]
  end

  def html_data_attributes
    super + [:category]
  end

  def visible(relation)
    if current_user.is_moderator?
      relation
    else
      relation.undeleted
    end
  end

  def searchable_attributes
    %i[id created_at updated_at category body is_deleted creator user]
  end
end
