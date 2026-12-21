# frozen_string_literal: true

class UserNameChangeRequestPolicy < ApplicationPolicy
  alias_method :name_change, :record

  def index?
    !current_user.is_anonymous?
  end

  def show?
    current_user.is_moderator? || (!current_user.is_anonymous? && !name_change.user.is_deleted?) || (name_change.user == current_user)
  end

  def create?
    (current_user.name_errors.present? || unbanned?) && (name_change.user == current_user || can_rename_user?)
  end

  def can_rename_user?
    current_user.is_moderator? && name_change.user.level < User::Levels::MODERATOR
  end

  def permitted_attributes_for_create
    [:user_id, :desired_name]
  end

  def visible(relation)
    if current_user.is_moderator?
      relation
    elsif current_user.is_anonymous?
      relation.none
    else
      relation.where(user: User.undeleted)
    end
  end

  def searchable_attributes
    %i[id created_at updated_at user original_name desired_name]
  end
end
