# frozen_string_literal: true

class AutocompleteController < ApplicationController
  respond_to :html, :xml, :json

  def index
    @query = params.dig(:search, :query)
    @type = params.dig(:search, :type)
    raise ActionController::BadRequest, "search[query] and search[type] must be strings" unless [@query, @type].all? { |value| value.nil? || value.is_a?(String) }
    @autocomplete = authorize AutocompleteService.new(@query, @type, current_user: CurrentUser.user, limit: params[:limit])

    @results = @autocomplete.autocomplete_results
    # Shared caches key autocomplete responses by URL, so the format must be fixed by the URL.
    cache_publicly = request.path_parameters[:format].present? && @autocomplete.cache_publicly?

    expires_in @autocomplete.cache_duration, stale_while_revalidate: @autocomplete.stale_while_revalidate_duration, public: cache_publicly unless response.cache_control.present?
    respond_with(@results, layout: false)
  end
end
