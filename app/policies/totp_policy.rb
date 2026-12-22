# frozen_string_literal: true

class TOTPPolicy < ApplicationPolicy
  alias_method :user, :record

  def edit?
    user == current_user
  end

  def update?
    user == current_user
  end

  def destroy?
    user == current_user
  end

  def rate_limit_for_write(**_options)
    { rate: 1.0 / 1.minute, burst: 10 }
  end
end
