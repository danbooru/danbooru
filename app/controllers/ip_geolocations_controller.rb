# frozen_string_literal: true

class IpGeolocationsController < ApplicationController
  requires_reauthentication only: [:index]
  respond_to :html, :json, :xml

  def index
    @ip_geolocations = authorize IpGeolocation.visible(current_user).paginated_search(params, max_limit: 100, count_pages: true)

    respond_with(@ip_geolocations)
  end
end
