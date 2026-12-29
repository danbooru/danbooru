# frozen_string_literal: true

class LoginSessionPolicy < ApplicationPolicy
  def index?
    !user.is_anonymous?
  end

  def destroy?
    record.user == user
  end

  def visible(relation)
    relation.where(user: user)
  end

  # Login IDs and session IDs are secrets stored in the session cookie, so they can only be searched by exact match.
  def searchable_attributes
    [:id, :created_at, :updated_at, :user, :status, :last_seen_at, { login_id: :exact, session_id: :exact }]
  end

  def api_attributes
    super - [:login_id, :session_id]
  end
end
