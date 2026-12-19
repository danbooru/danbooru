# frozen_string_literal: true

# Verifies a login from a new location, from the link in the login verification email. Opening the link only shows the
# login, and the form on that page verifies it, so email scanners that open links can't verify logins.
class LoginVerificationsController < ApplicationController
  respond_to :html
  after_action :no_store

  rescue_from ActiveSupport::MessageVerifier::InvalidSignature, ActiveRecord::RecordNotFound do
    render :new, status: 404
  end

  def new
    authorize UserEvent, policy_class: LoginVerificationPolicy
    @login_event = find_login_event
    respond_with(@login_event)
  end

  def create
    authorize UserEvent, policy_class: LoginVerificationPolicy
    @login_event = find_login_event
    @login_event.verify_login!(request)
    respond_with(@login_event, location: CurrentUser.user.is_anonymous? ? login_path : root_path, notice: "New location verified. Log in again on the new device")
  end

  private

  def find_login_event
    UserEvent.login_pending_verification.find_by_token_for!(:login_verification, params.expect(:signed_login_event).to_s)
  end
end
