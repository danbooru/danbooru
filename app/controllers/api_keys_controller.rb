# frozen_string_literal: true

class ApiKeysController < ApplicationController
  before_action :requires_reauthentication
  after_action :no_store
  respond_to :html, :json, :xml

  def index
    params[:search][:user_id] = params[:user_id] if params[:user_id].present?
    @api_keys = authorize ApiKey.visible(CurrentUser.user).paginated_search(params, count_pages: true)
    @api_keys = @api_keys.includes(:user) if request.format.html?
    respond_with(@api_keys)
  end

  def new
    @api_key = authorize ApiKey.new(user: CurrentUser.user, **permitted_attributes(ApiKey))
    respond_with(@api_key)
  end

  def edit
    @api_key = authorize ApiKey.find(params[:id])
    respond_with(@api_key)
  end

  def create
    # The key is only shown once, on the page rendered by this request. The API never returns it, so a key created
    # through the API couldn't be used.
    raise ActionController::UnknownFormat unless request.format.html?

    @api_key = authorize ApiKey.new(user: CurrentUser.user, request: request, **permitted_attributes(ApiKey))

    # Render the form explicitly when saving fails. `respond_with` would render the create template, which shows the
    # unsaved key.
    if @api_key.save
      render :create
    else
      render :new
    end
  end

  def update
    @api_key = authorize ApiKey.find(params[:id])
    @api_key.update(request: request, **permitted_attributes(@api_key))

    respond_with(@api_key, location: user_api_keys_path(CurrentUser.user.id))
  end

  def destroy
    @api_key = authorize ApiKey.find(params[:id])
    @api_key.request = request
    @api_key.destroy

    respond_with(@api_key, location: user_api_keys_path(CurrentUser.user.id))
  end
end
