# frozen_string_literal: true

class PasswordResetsController < ApplicationController
  respond_to :html, :xml, :json
  after_action :no_store

  verify_captcha only: :create

  rescue_from ActiveSupport::MessageVerifier::InvalidSignature do
    redirect_to password_reset_path, notice: "Password reset link is invalid or expired. Request a new one.", status: 303
  end

  rescue_from Pundit::NotAuthorizedError do
    redirect_to profile_path, notice: "Already logged in"
  end

  # Show the password reset request page.
  def show
    authorize current_user, policy_class: PasswordResetPolicy
  end

  # Show the change password form.
  def edit
    @user = authorize User.find_by_token_for!(:password_reset, signed_id), policy_class: PasswordResetPolicy
  end

  # Send the password reset email.
  def create
    name_or_email = user_params[:name]
    @user = authorize User.find_by_name_or_email(name_or_email), policy_class: PasswordResetPolicy

    # Look up the IP even if the account doesn't exist, so the time it takes doesn't reveal whether it does.
    IpGeolocation.find_or_lookup!(request.remote_ip)
    @user&.request_password_reset!(request)

    if Danbooru::EmailAddress.is_valid?(name_or_email)
      flash[:notice] = "Check your email. You will be sent a password reset link if an account with this email exists"
    else
      flash[:notice] = "Check your email. You will be sent a password reset link if this account has an email address"
    end

    redirect_to password_reset_path
  end

  # Change the user's password.
  def update
    @user = authorize User.find_by_token_for!(:password_reset, signed_id), policy_class: PasswordResetPolicy

    success = @user.reset_password(
      new_password: user_params[:password],
      password_confirmation: user_params[:password_confirmation],
      verification_code: user_params[:verification_code],
      request: request,
    )

    if success
      UserLogin.new(user: @user, request: request).create_login_session!(:login)
      notice = "Password updated"
    end

    respond_with(@user, notice: notice)
  end

  private

  def user_params
    pundit_params_for(User)
  end

  def signed_id
    signed_id = user_params[:signed_id]
    raise ActionController::BadRequest, "signed_id must be a string" unless signed_id.nil? || signed_id.is_a?(String)

    signed_id
  end
end
