# frozen_string_literal: true

class IpAddressPolicy < ApplicationPolicy
  def show?
    user.is_moderator?
  end

  def rate_limit_for_show(**_options)
    { rate: 1.0 / 10.seconds, burst: 30 }
  end

  def html_data_attributes
    super & record.attributes.keys.map(&:to_sym)
  end
end
