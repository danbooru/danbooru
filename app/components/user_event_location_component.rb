# frozen_string_literal: true

# The city and country of a user event, linked to searches for other events from the same place.
class UserEventLocationComponent < ApplicationComponent
  attr_reader :user_event, :search

  delegate :ip_addr, :city, :country, to: :user_event

  # @rbs user_event: UserEvent -- The event to show the location of.
  # @rbs search: untyped -- The search params to add the links' filters to. By default, the links replace the search.
  # @rbs return: void
  def initialize(user_event:, search: {})
    super
    @user_event = user_event
    @search = search
  end

  def render? #: bool
    ip_addr.is_tor? || (city.present? && country.present?)
  end
end
