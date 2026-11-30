# frozen_string_literal: true

class ModeratorDashboardController < ApplicationController
  def show
    options = search_params.to_h.symbolize_keys.slice(:min_date, :max_level)
    raise ActionController::BadRequest, "search[min_date] and search[max_level] must be strings" unless options.values.all?(String)

    options[:min_date] = options[:min_date].parse_date! if options[:min_date].present?
    @dashboard = authorize ModeratorDashboard.new(**options)
  end
end
