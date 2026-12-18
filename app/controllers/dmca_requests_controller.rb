# frozen_string_literal: true

class DmcaRequestsController < ApplicationController
  respond_to :html
  respond_to :json, only: [:index, :show, :update, :ban]

  requires_reauthentication only: [:index, :show, :update, :ban]
  before_action :require_html_format, only: [:new, :create, :template]
  after_action :no_store, only: [:index, :show, :create, :update, :ban]

  def index
    @dmca_requests = authorize(DmcaRequest).visible(CurrentUser.user).paginated_search(params, max_limit: 200, count_pages: true)

    respond_with(@dmca_requests)
  end

  def show
    @dmca_request = authorize(DmcaRequest).visible(CurrentUser.user).find(params.expect(:id))

    respond_with(@dmca_request)
  end

  def new
    @dmca = authorize DmcaRequest.new(permitted_attributes(DmcaRequest))

    respond_with(@dmca)
  end

  def create
    @dmca = DmcaRequest.new(request: request, **permitted_attributes(DmcaRequest))
    authorize @dmca

    if @dmca.save
      respond_with(@dmca)
    else
      # `respond_with` normally renders the create template on error.
      respond_with(@dmca, template: "dmca_requests/new", status: 422)
    end
  rescue RateLimiter::RateLimitError
    message = @dmca.errors.any? ? "You're submitting too fast. Wait a few seconds and try again" : "You've submitted too many DMCA notices. Wait a few minutes and try again"
    @dmca.errors.clear
    @dmca.errors.add(:base, message)

    respond_with(@dmca, template: "dmca_requests/new", status: 429)
  end

  def update
    @dmca_request = authorize(DmcaRequest).visible(CurrentUser.user).find(params.expect(:id))
    @dmca_request.with_lock { @dmca_request.update(updater: CurrentUser.user, **permitted_attributes(@dmca_request)) }

    if @dmca_request.errors.any?
      notice = @dmca_request.errors.full_messages.to_sentence
    elsif @dmca_request.saved_change_to_status?
      notice = "DMCA request ##{@dmca_request.id} marked as #{@dmca_request.status}"
    end

    respond_with(@dmca_request) do |format|
      format.html { redirect_back_or_to dmca_requests_path, notice: notice }
    end
  end

  def ban
    @dmca_request = authorize(DmcaRequest).visible(CurrentUser.user).find(params.expect(:id))
    @dmca_request.ban_posts(CurrentUser.user)

    respond_with(@dmca_request, notice: "Banning #{helpers.pluralize(@dmca_request.unbanned_posts.count, "post")}") do |format|
      format.html { redirect_to @dmca_request }
    end
  end

  def template
    authorize DmcaRequest
  end

  private

  def require_html_format
    raise ActionController::UnknownFormat unless request.format.html?
  end
end
