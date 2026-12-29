# frozen_string_literal: true

class UserEventsController < ApplicationController
  respond_to :html, :json, :xml
  before_action -> { requires_reauthentication if policy(UserEvent).can_see_events_by_others? && !own_events? }
  after_action :no_store

  def index
    user_id = params.expect(:user_id) if params[:user_id].present?
    @defaults = { user_id: user_id }
    @mode = params[:mode] || (user_id.present? ? "list" : "table")
    @user_events = UserEvent.visible(current_user)
    # The search can override the user_id, so limit the results to what can be seen without reauthenticating.
    @user_events = @user_events.where(user: current_user) if own_events?
    @user_events = authorize @user_events.paginated_search(params, max_limit: 100, count_pages: user_id.present? || params[:search].present?, defaults: @defaults)

    if request.format.html?
      @user = User.find(user_id) if user_id.present?
      @user_events = @user_events.includes(:user, :ip_geolocation)
    end

    respond_with(@user_events)
  end

  private

  def own_events?
    params[:user_id] == current_user.id.to_s
  end
end
