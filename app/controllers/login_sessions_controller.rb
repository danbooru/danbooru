# frozen_string_literal: true

# Lists the places where the current user is logged in, and lets them log out their other sessions.
class LoginSessionsController < ApplicationController
  respond_to :html, :json, :xml

  def index
    @user = current_user
    @login_sessions = authorize LoginSession.visible(current_user).active.order(last_seen_at: :desc, id: :desc).paginated_search(params, max_limit: 100, count_pages: true)
    @login_sessions = @login_sessions.includes(login_event: :ip_geolocation) if request.format.html?

    respond_with(@login_sessions)
  end

  def show
    @login_session = authorize LoginSession.visible(current_user).active.find(params.expect(:id))

    respond_with(@login_session) do |format|
      format.html { redirect_to login_sessions_path(search: { id: @login_session.id }) }
    end
  end

  def destroy
    # Don't let a leaked API key log the user out.
    raise User::PrivilegeError if SessionLoader.new(request).has_api_authentication?

    @login_session = authorize LoginSession.visible(current_user).active.where.not(login_id: session[:login_id]).find(params.expect(:id))
    @login_session.revoke_by_user!(request)

    respond_with(@login_session, notice: "Session logged out", location: login_sessions_path)
  end
end
