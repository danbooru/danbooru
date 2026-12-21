# frozen_string_literal: true

class IpAddressPolicy < ApplicationPolicy
  alias_method :ip_address, :record

  def show?
    current_user.is_moderator?
  end

  def html_data_attributes
    super & ip_address.attributes.keys.map(&:to_sym)
  end
end
