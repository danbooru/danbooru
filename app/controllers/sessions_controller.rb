# frozen_string_literal: true

class SessionsController < ApplicationController
  respond_to :html

  verify_captcha only: :create
  skip_before_action :require_2fa, :redirect_if_name_invalid?, only: [:confirm_password, :reauthenticate, :destroy, :logout]
  skip_before_action :ip_ban_check, only: [:create, :verify_totp] # Moderators can log in from IP banned addresses; checked in SessionLoader.
  after_action :no_store

  rescue_from ActiveSupport::MessageVerifier::InvalidSignature do
    redirect_to login_path, notice: "Login expired. Login again to continue", status: 303
  end

  def new
    # Links in login verification emails sent before the login verification page existed. Checked before `authorize`,
    # since the link may be opened on a device where the user is already logged in.
    if params[:signed_login_event].present?
      skip_authorization
      redirect_to new_login_verification_path(signed_login_event: params.expect(:signed_login_event).to_s)
      return
    end

    @session = authorize SessionLoader.new(request)
    @url = local_path(params.dig(:session, :url).presence || params[:url]) || root_path
    respond_with(@session)
  end

  # Verify the user's password and either log them in, or show them the 2FA page if they have 2FA enabled.
  def create
    @session = authorize SessionLoader.new(request)
    @user = @session.login(params.dig(:session, :name), params.dig(:session, :password))
    @url = local_path(params.dig(:session, :url).presence || params[:url]) || root_path

    if @user&.totp.present?
      render :confirm_totp
    elsif @user
      redirect_to @url
    else
      render :new, status: 401
    end
  end

  # Ask for the user's password before sensitive actions.
  def confirm_password
    @user = current_user
    @session = authorize SessionLoader.new(request)
    @url = local_path(params.dig(:session, :url).presence || params[:url]) || root_path
  end

  # Verify the user's password and 2FA code before sensitive actions.
  def reauthenticate
    @user = current_user
    @session = authorize SessionLoader.new(request)
    @url = local_path(params.dig(:session, :url).presence || params[:url]) || root_path

    if @session.reauthenticate(@user, params.dig(:session, :password), params.dig(:session, :verification_code))
      redirect_to @url
    else
      render :confirm_password
    end
  end

  # Verify the user's 2FA code after they log in with their password.
  def verify_totp
    totp = params.expect(totp: [:user_id, :code, :url])
    @user = User.find_signed!(totp[:user_id].to_s, purpose: "verify_totp/#{session[:session_id]}")
    @url = local_path(totp[:url]) || root_path
    @session = authorize SessionLoader.new(request)

    if @session.verify_totp!(@user, totp[:code])
      redirect_to @url
    elsif @user.totp.blank? # 2FA was disabled after the user entered their password
      redirect_to login_path(url: @url), notice: "Two-factor authentication was disabled. Please login again"
    else
      @user.totp.errors.add(:code, @user.totp_code_error(totp[:code]))
      render :confirm_totp
    end
  end

  def destroy
    @session = authorize SessionLoader.new(request)
    @session.logout(current_user)
    response.headers["Clear-Site-Data"] = '"cache"'
    redirect_to root_path, notice: "You are now logged out", status: 303
  end

  def logout
    @session = authorize SessionLoader.new(request)
    render layout: "blank"
  end
end
