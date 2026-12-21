# frozen_string_literal: true

class ModerationReportPolicy < ApplicationPolicy
  alias_method :moderation_report, :record

  def index?
    !current_user.is_anonymous?
  end

  def show?
    !current_user.is_anonymous?
  end

  def create?
    unbanned? && moderation_report.model_type.in?(ModerationReport::MODEL_TYPES) && policy(moderation_report.model).try(:reportable?)
  end

  def update?
    current_user.is_moderator?
  end

  def can_see_moderation_reports?
    current_user.is_moderator?
  end

  def rate_limit_for_create(**_options)
    { rate: 1.0 / 1.minute, burst: 10 }
  end

  def permitted_attributes_for_create
    [:model_type, :model_id, :reason]
  end

  def permitted_attributes_for_update
    [:status]
  end

  def visible(relation)
    if current_user.is_moderator?
      relation
    elsif !current_user.is_anonymous?
      relation.where(creator: current_user)
    else
      relation.none
    end
  end

  def searchable_attributes
    %i[id created_at updated_at reason creator model status]
  end
end
