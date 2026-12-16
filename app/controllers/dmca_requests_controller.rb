# frozen_string_literal: true

class DmcaRequestsController < ApplicationController
  respond_to :html
  respond_to :json, only: [:index, :show, :update]

  requires_reauthentication only: [:index, :show, :update]
  before_action :require_html_format, only: [:new, :create, :template]
  after_action :no_store, only: [:index, :show, :create, :update]

  def index
    authorize DmcaRequest
    @dmca_requests = DmcaRequest.visible(CurrentUser.user).paginated_search(params, max_limit: 200, count_pages: true)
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

    @dmca = DmcaRequest.new(dmca_params.permit(policy(DmcaRequest).permitted_attributes_for_create))

    # Show the form again with the user's input on every error, so they don't have to fill in the whole form again.
    @dmca.valid?
    @dmca.errors.add(:base, "You must agree to the perjury statement") unless params[:perjury_agree].to_s.truthy?
    @dmca.errors.add(:base, "You must agree to the good faith statement") unless params[:good_faith_agree].to_s.truthy?
    @dmca.errors.add(:base, "The captcha wasn't completed. Please try again") unless CaptchaService.new.verify_request(request)

    if @dmca.errors.any?
      skip_authorization
      return render_form(status: 422)
    end

    authorize @dmca
    @dmca.save!

    UserMailer.with_request(request, dmca: @dmca).dmca_complaint.deliver_later

    # Rate limit confirmation emails per canonical recipient so attackers with many IPs or email aliases can't flood someone's inbox.
    canonical_email = Danbooru::EmailAddress.canonicalize(@dmca.submitter_email)&.to_s || @dmca.submitter_email.downcase
    recipient_key = "email/#{Digest::SHA256.hexdigest(canonical_email)}"
    limited = RateLimiter.new("dmca_requests:email", [recipient_key], rate: 1.0 / 15.minutes, burst: 3).limited?
    # The Mail gem encodes line breaks in addresses, so the address can't add headers.
    UserMailer.with_request(request, dmca: @dmca).dmca_confirmation.deliver_later unless limited
  rescue RateLimiter::RateLimitError
    @dmca.errors.add(:base, "You've submitted too many DMCA notices. Wait 15 minutes and try again")
    render_form(status: 429)
  end

  def update
    authorize DmcaRequest
    @dmca_request = DmcaRequest.visible(CurrentUser.user).find(params.expect(:id))
    @dmca_request.with_lock { @dmca_request.update(updater: CurrentUser.user, **permitted_attributes(@dmca_request)) }

    if @dmca_request.errors.any?
      notice = @dmca_request.errors.full_messages.to_sentence
    elsif params[:ban_posts].to_s.truthy?
      notice = "Banning #{helpers.pluralize(@dmca_request.unbanned_posts.count, "post")} from DMCA request ##{@dmca_request.id}"
      BanDmcaRequestPostsJob.perform_later(@dmca_request, CurrentUser.user)
    elsif @dmca_request.saved_change_to_status?
      notice = "DMCA request ##{@dmca_request.id} marked as #{@dmca_request.status}"
    end

    respond_with(@dmca_request) do |format|
      format.html { redirect_back_or_to dmca_requests_path, notice: notice }
    end
  end

  def template
    authorize DmcaRequest
  end

  private

  def render_form(status:)
    flash.now[:notice] = @dmca.errors.full_messages.join("; ")
    render :new, status: status
  end

  def require_html_format
    raise ActionController::UnknownFormat unless request.format.html?
  end
end
