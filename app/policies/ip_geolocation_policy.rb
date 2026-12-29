# frozen_string_literal: true

class IpGeolocationPolicy < ApplicationPolicy
  def index?
    user.is_moderator?
  end

  def rate_limit_for_index(**_options)
    { rate: 1.0 / 10.seconds, burst: 30 }
  end

  def visible(relation)
    if user.is_moderator?
      relation
    else
      relation.none
    end
  end

  def searchable_attributes
    %i[id created_at updated_at ip_addr network asn is_proxy latitude longitude organization time_zone continent country region city carrier provider ip_type operator checked_at]
  end
end
