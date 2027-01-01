# frozen_string_literal: true

class CountFixPolicy < ApplicationPolicy
  def create?
    !user.is_anonymous?
  end

  def rate_limit_for_create(**_options)
    { rate: 1.0 / 1.minute, burst: 10 }
  end
end
