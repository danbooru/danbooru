# frozen_string_literal: true

class NewsUpdatePolicy < ApplicationPolicy
  def index?
    current_user.is_admin?
  end

  def create?
    current_user.is_admin?
  end

  def update?
    current_user.is_admin?
  end

  def permitted_attributes
    [:message, :duration, :is_deleted]
  end

  def visible(relation)
    if current_user.is_admin?
      relation
    else
      relation.none
    end
  end

  def searchable_attributes
    %i[id created_at updated_at message creator updater]
  end
end
