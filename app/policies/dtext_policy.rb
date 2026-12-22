# frozen_string_literal: true

class DtextPolicy < ApplicationPolicy
  def create?
    !current_user.is_anonymous?
  end

  def rate_limit_for_create(**_options)
    { rate: 30.0 / 1.minute, burst: 30 }
  end
end
