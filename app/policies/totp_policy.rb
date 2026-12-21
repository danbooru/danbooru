# frozen_string_literal: true

class TOTPPolicy < ApplicationPolicy
  def edit?
    record == current_user
  end

  def update?
    record == current_user
  end

  def destroy?
    record == current_user
  end

  def rate_limit_for_write(**_options)
    { rate: 1.0 / 1.minute, burst: 10 }
  end
end
