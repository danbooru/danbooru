# frozen_string_literal: true

class PasswordPolicy < ApplicationPolicy
  def edit?
    record.id == user.id
  end

  def update?
    edit? && !user.is_anonymous?
  end

  def rate_limit_for_update(**_options)
    { rate: 1.0 / 10.minutes, burst: 20 }
  end
end
