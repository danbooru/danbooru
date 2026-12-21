# frozen_string_literal: true

class PasswordPolicy < ApplicationPolicy
  alias_method :user, :record

  def edit?
    user.id == current_user.id
  end

  def update?
    edit? && !current_user.is_anonymous?
  end

  def rate_limit_for_update(**_options)
    { rate: 1.0 / 10.minutes, burst: 20 }
  end
end
