# frozen_string_literal: true

class UserLoginPolicy < ApplicationPolicy
  # Login action
  def create?
    user.is_anonymous?
  end

  # Logout action. Only for login sessions, since API keys don't have a session to end.
  def destroy?
    !SessionLoader.new(record.request).has_api_authentication?
  end

  # Enter password before sensitive actions. Only for login sessions, since API keys can't be used for these actions.
  def reauthenticate?
    !user.is_anonymous? && !SessionLoader.new(record.request).has_api_authentication?
  end

  def rate_limit_for_create(**_options)
    { rate: 1.0 / 5.minutes, burst: 10 }
  end

  def rate_limit_for_reauthenticate(**_options)
    { rate: 1.0 / 5.minutes, burst: 10, action: "sessions:create" }
  end

  def rate_limit_for_verify_totp(**_options)
    { rate: 1.0 / 5.minutes, burst: 20 }
  end

  alias_method :new?, :create?
  alias_method :verify_totp?, :create?
  alias_method :logout?, :destroy?
  alias_method :confirm_password?, :reauthenticate?
end
