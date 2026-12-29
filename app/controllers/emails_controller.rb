# frozen_string_literal: true

class EmailsController < ApplicationController
  # Don't combine `only:` and `if:` here. Rails skips the callback if either one matches.
  skip_before_action :require_2fa, if: -> { action_name == "verify" && params[:email_verification_key].present? }
  requires_reauthentication only: [:index, :edit, :update, :destroy]
  after_action :no_store
  respond_to :html, :xml, :json

  def index
    @email_addresses = authorize EmailAddress.visible(current_user).paginated_search(params, max_limit: 20, count_pages: true)
    @email_addresses = @email_addresses.includes(:user) if request.format.html?
    respond_with(@email_addresses)
  end

  def show
    if params[:user_id]
      @user = User.find(params.expect(:user_id))
      authorize EmailAddress.new(user_id: @user.id)
      @email_address = @user.email_address
    else
      @email_address = authorize EmailAddress.find(params[:id])
      @user = @email_address.user
    end

    # Users can see their own email without reauthenticating, so that API keys can still read it.
    requires_reauthentication unless @user == current_user
    return if performed?

    raise ActiveRecord::RecordNotFound if @email_address.nil?
    respond_with(@email_address)
  end

  def edit
    @email_address = authorize email_address
    @user = @email_address.user if request.format.html?

    respond_with(@email_address)
  end

  def update
    @email_address = email_address
    @email_address.assign_attributes(request: request, updater: current_user, **permitted_attributes(@email_address))
    authorize @email_address
    @email_address.save(context: :deliverable)
    @user = @email_address.user

    if @email_address.user == current_user
      respond_with(@email_address, notice: "Check your email to confirm your new address", location: settings_path)
    else
      respond_with(@email_address, notice: "Updated email address", location: edit_admin_user_path(@email_address.user))
    end
  end

  def destroy
    @email_address = authorize email_address
    @email_address.attributes = { request: request, updater: current_user }
    @email_address.destroy

    respond_with(@email_address, notice: "Email address removed") do |format|
      format.html { redirect_to settings_path, status: 303 }
    end
  end

  def verify
    @user = User.find(params.expect(:user_id))

    if params[:email_verification_key].present?
      @email_address = EmailAddress.find_by_token_for(:verification, params[:email_verification_key].to_s)
      raise Pundit::NotAuthorizedError unless @email_address.present? && @email_address.user_id == @user.id

      skip_authorization
      @email_address.request = request
      @email_address.verify!
      flash[:notice] = "Email address verified"
      redirect_to @email_address.user
    else
      authorize EmailAddress.new(user_id: @user.id)
      @email_address = @user.email_address

      if @email_address.blank?
        redirect_to edit_user_email_path(@user)
      else
        respond_with(@user)
      end
    end
  end

  def send_confirmation
    @user = authorize User.find(params[:user_id]), policy_class: EmailAddressPolicy
    UserMailer.with_request(request).welcome_user(@user).deliver_later

    flash[:notice] = "Confirmation email sent to #{@user.email_address.address}. Check your email to confirm your address"
    redirect_to @user
  end

  private

  def email_address
    if params[:user_id]
      EmailAddress.find_or_initialize_by(user: User.find(params.expect(:user_id)))
    else
      EmailAddress.find(params[:id])
    end
  end
end
