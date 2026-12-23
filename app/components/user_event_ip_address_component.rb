# frozen_string_literal: true

# The IP address of a user event, linked to a search for other events from the same network. Moderators also see whether
# it's a proxy, and a link to the IP's details.
class UserEventIpAddressComponent < ApplicationComponent
  attr_reader :user_event, :current_user, :search, :classes

  delegate :ip_addr, to: :user_event

  # @rbs user_event: UserEvent -- The event to show the IP address of.
  # @rbs current_user: User -- The current user.
  # @rbs search: untyped -- The search params to add the links' filters to. By default, the links replace the search.
  # @rbs classes: String? -- Extra CSS classes for the component.
  # @rbs return: void
  def initialize(user_event:, current_user:, search: {}, classes: nil)
    super
    @user_event = user_event
    @current_user = current_user
    @search = search
    @classes = classes
  end

  def network #: Danbooru::IpAddress
    if ip_addr.is_tor?
      ip_addr.supernet(64)
    else
      ip_addr.subnet
    end
  end

  def show_details? #: bool
    IpAddressPolicy.new(current_user, ip_addr).show?
  end

  def proxy? #: bool
    user_event.is_proxy? || ip_addr.is_tor?
  end
end
