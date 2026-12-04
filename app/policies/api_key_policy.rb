# frozen_string_literal: true

class ApiKeyPolicy < ApplicationPolicy
  def new?
    !user.is_anonymous?
  end

  def create?
    !user.is_anonymous?
  end

  def index?
    !user.is_anonymous?
  end

  def edit?
    record.user == user
  end

  def update?
    record.user == user
  end

  def destroy?
    record.user == user
  end

  # The expiration date can only be set when the key is created.
  def permitted_attributes_for_create
    permitted_attributes + [:expires_in]
  end

  def permitted_attributes
    [:name, :permitted_ip_addresses, { permissions: [] }]
  end

  def visible(relation)
    relation.where(user: user)
  end

  def searchable_attributes
    %i[id created_at updated_at user]
  end

  def api_attributes
    super - [:key]
  end
end
