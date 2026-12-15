# frozen_string_literal: true

class UserNameChangeRequestsController < ApplicationController
  respond_to :html, :json, :xml

  skip_before_action :redirect_if_name_invalid?
  requires_reauthentication only: [:new, :create]

  def index
    @change_requests = authorize UserNameChangeRequest.visible(CurrentUser.user).paginated_search(params)
    @change_requests = @change_requests.includes(:user) if request.format.html?
    respond_with(@change_requests)
  end

  def show
    @change_request = authorize UserNameChangeRequest.find(params[:id])
    respond_with(@change_request)
  end

  def new
    attributes = permitted_attributes(UserNameChangeRequest)
    user_id = params[:id].present? ? params.expect(:id) : attributes[:user_id].presence
    @user = user_id ? User.find(user_id) : CurrentUser.user
    @change_request = authorize UserNameChangeRequest.new(**attributes, user: @user)
    respond_with(@change_request)
  end

  def create
    attributes = permitted_attributes(UserNameChangeRequest)
    user = User.find(attributes[:user_id])
    @change_request = authorize UserNameChangeRequest.new(updater: CurrentUser.user, original_name: user.name, **attributes)
    @change_request.save

    respond_with(@change_request, notice: "Name changed", location: @change_request.user)
  end
end
