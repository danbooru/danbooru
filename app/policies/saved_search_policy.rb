# frozen_string_literal: true

class SavedSearchPolicy < ApplicationPolicy
  alias_method :saved_search, :record

  def index?
    !current_user.is_anonymous?
  end

  def create?
    !current_user.is_anonymous?
  end

  def update?
    saved_search.user_id == current_user.id
  end

  def rate_limit_for_write(**_options)
    { action: "saved_searches:write", rate: 12.0 / 1.minute, burst: 80 } # 720 per hour, 800 in first hour
  end

  def permitted_attributes
    [:query, :label_string]
  end

  def visible(relation)
    if current_user.is_anonymous?
      relation.none
    else
      relation.where(user: current_user)
    end
  end

  def searchable_attributes
    %i[id created_at updated_at query]
  end
end
