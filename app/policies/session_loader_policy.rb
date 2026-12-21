# frozen_string_literal: true

class SessionLoaderPolicy < ApplicationPolicy
  alias_method :session_loader, :record

  # Login action
  def create?
    current_user.is_anonymous?
  end

  # Logout action
  def destroy?
    true
  end

  # Enter password before sensitive actions. Only for login sessions, since API keys can't be used for these actions.
  def reauthenticate?
    !current_user.is_anonymous? && !session_loader.has_api_authentication?
  end

  def rate_limit_for_create(**_options)
    { rate: 1.0 / 5.minutes, burst: 5 }
  end

  def rate_limit_for_reauthenticate(**_options)
    { rate: 1.0 / 5.minutes, burst: 5, action: "sessions:create" }
  end

  def rate_limit_for_verify_totp(**_options)
    { rate: 1.0 / 30.minutes, burst: 50 }
  end

  alias_method :new?, :create?
  alias_method :verify_totp?, :create?
  alias_method :logout?, :destroy?
  alias_method :confirm_password?, :reauthenticate?
end
