# frozen_string_literal: true

class DmailPolicy < ApplicationPolicy
  alias_method :dmail, :record

  def create?
    unbanned?
  end

  def index?
    !current_user.is_anonymous?
  end

  def mark_all_as_read?
    !current_user.is_anonymous?
  end

  def update?
    !current_user.is_anonymous? && dmail.owner_id == current_user.id
  end

  def show?
    return true if current_user.is_moderator? && dmail.moderation_reports.exists?
    !current_user.is_anonymous? && dmail.owner_id == current_user.id
  end

  def reportable?
    unbanned? && dmail.owner_id == current_user.id && dmail.is_recipient? && !dmail.is_automated? && !dmail.from.is_moderator? && dmail.created_at.after?(1.year.ago)
  end

  def rate_limit_for_create(**_options)
    if current_user.is_builder?
      { action: "dmails:create", rate: 4.0 / 1.minute, burst: 60 } # 240 per hour, 300 in first hour
    elsif current_user.dmails.sent.exists?(created_at: ..24.hours.ago)
      { action: "dmails:create", rate: 1.0 / 1.minute, burst: 5 } # 60 per hour, 65 in first hour
    else
      { action: "dmails:create", rate: 1.0 / 2.minutes, burst: 5 } # 30 per hour, 35 in first hour
    end
  end

  def permitted_attributes_for_create
    [:title, :body, :to_name, :to_id]
  end

  def permitted_attributes_for_update
    [:is_read, :is_deleted]
  end

  def visible(relation)
    if current_user.is_anonymous?
      relation.none
    elsif current_user.is_moderator?
      relation.where(owner: current_user).or(relation.where(id: ModerationReport.where(model_type: "Dmail").select(:model_id)))
    else
      relation.where(owner: current_user)
    end
  end

  def searchable_attributes
    %i[id created_at updated_at is_read is_deleted title body to from]
  end

  def api_attributes
    if dmail.owner_id == current_user.id
      super + [:key]
    else
      super
    end
  end
end
