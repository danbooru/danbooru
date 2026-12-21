# frozen_string_literal: true

class ApiKeyPolicy < ApplicationPolicy
  alias_method :api_key, :record

  def new?
    !current_user.is_anonymous?
  end

  def create?
    !current_user.is_anonymous?
  end

  def index?
    !current_user.is_anonymous?
  end

  def edit?
    api_key.user == current_user
  end

  def update?
    api_key.user == current_user
  end

  def destroy?
    api_key.user == current_user
  end

  def permitted_attributes
    [:name, :permitted_ip_addresses, { permissions: [] }]
  end

  def visible(relation)
    relation.where(user: current_user)
  end

  def searchable_attributes
    %i[id created_at updated_at user]
  end

  def api_attributes
    super - [:key]
  end
end
