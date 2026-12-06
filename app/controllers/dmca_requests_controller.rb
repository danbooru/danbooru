# frozen_string_literal: true

class DmcaRequestsController < ApplicationController
  respond_to :html, :xml, :json

  before_action :requires_reauthentication, only: [:index, :show, :update]

  def index
    @dmca_requests = authorize DmcaRequest.visible(CurrentUser.user).paginated_search(params, count_pages: true)
    respond_with(@dmca_requests)
  end

  def show
    authorize DmcaRequest
    @dmca_request = DmcaRequest.visible(CurrentUser.user).find(params.expect(:id))

    respond_with(@dmca_request)
  end

  def new
    @dmca = authorize DmcaRequest.new
  end

  def create
    dmca_params = params.fetch(:dmca, nil)
    raise ActionController::BadRequest, "dmca parameter must be a hash" unless dmca_params.is_a?(ActionController::Parameters)

    @dmca = authorize DmcaRequest.new(dmca_params.permit(policy(DmcaRequest).permitted_attributes_for_create))

    if @dmca.save
      UserMailer.with_request(request, dmca: @dmca).dmca_complaint(to: Danbooru.config.dmca_email).deliver_later
      email_address = Danbooru::EmailAddress.parse(@dmca.email)
      # The Mail gem encodes line breaks in addresses, so the address can't add headers.
      UserMailer.with_request(request, dmca: @dmca).dmca_complaint(to: @dmca.email).deliver_later if email_address.present? && !email_address.undeliverable?
    else
      flash.now[:notice] = @dmca.errors.full_messages.join("; ")
      render :new, status: 422
    end
  end

  def update
    authorize DmcaRequest
    @dmca_request = DmcaRequest.visible(CurrentUser.user).find(params.expect(:id))
    @dmca_request.with_lock { @dmca_request.update(updater: CurrentUser.user, **permitted_attributes(@dmca_request)) }

    respond_with(@dmca_request) do |format|
      format.html { redirect_to dmca_requests_path, notice: @dmca_request.errors.full_messages.to_sentence.presence || "DMCA request ##{@dmca_request.id} marked as #{@dmca_request.status}" }
    end
  end

  def template
    authorize DmcaRequest
  end
end
