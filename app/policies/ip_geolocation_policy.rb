# frozen_string_literal: true

class IpGeolocationPolicy < ApplicationPolicy
  def index?
    current_user.is_moderator?
  end

  def visible(relation)
    if current_user.is_moderator?
      relation
    else
      relation.none
    end
  end

  def searchable_attributes
    %i[id created_at updated_at ip_addr network asn is_proxy latitude longitude organization time_zone continent country region city carrier provider ip_type operator checked_at]
  end
end
