# frozen_string_literal: true

class SessionsController < ApplicationController
  respond_to :html

  verify_captcha only: :create
  skip_before_action :require_2fa, :redirect_if_name_invalid?, only: [:confirm_password, :reauthenticate, :destroy, :logout]
  skip_before_action :ip_ban_check, only: [:create, :verify_totp] # Moderators can log in from IP banned addresses; checked in UserLogin.
  after_action :no_store

  rescue_from ActiveSupport::MessageVerifier::InvalidSignature do
    redirect_to login_path, notice: "Login expired. Login again to continue", status: 303
  end

  def new
    @session = authorize UserLogin.new(user: User.anonymous, request: request)
    @url = local_path(params.dig(:session, :url).presence || params[:url]) || root_path
    respond_with(@session)
  end

  # Verify the user's password and either log them in, or show them the 2FA page if they have 2FA enabled.
  def create
    authorize UserLogin
    name = params.dig(:session, :name)
    @user = User.find_by_name_or_email(name) || User.anonymous
    @session = UserLogin.new(user: @user, request: request)
    @url = local_path(params.dig(:session, :url).presence || params[:url]) || root_path

    case @session.login_with_password(name, params.dig(:session, :password))
    when :logged_in
      redirect_to @url
    when :needs_totp
      render :confirm_totp
    else
      render :new, status: 401
    end
  end

  # Ask for the user's password before sensitive actions.
  def confirm_password
    @user = current_user
    @session = authorize UserLogin.new(user: @user, request: request)
    @url = local_path(params.dig(:session, :url).presence || params[:url]) || root_path
  end

  # Verify the user's password and 2FA code before sensitive actions.
  def reauthenticate
    @user = current_user
    @session = authorize UserLogin.new(user: @user, request: request)
    @url = local_path(params.dig(:session, :url).presence || params[:url]) || root_path

    if @session.reauthenticate(params.dig(:session, :password), params.dig(:session, :verification_code))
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
    @session = authorize UserLogin.new(user: @user, request: request)

    case @session.login_with_totp(totp[:code])
    when :logged_in
      redirect_to @url
    when :totp_disabled
      redirect_to login_path(url: @url), notice: "Two-factor authentication was disabled. Please login again"
    else
      @user.totp.errors.add(:code, @user.totp_code_error(totp[:code]))
      render :confirm_totp
    end
  end

  def destroy
    @session = authorize UserLogin.new(user: current_user, request: request)
    @session.logout
    response.headers["Clear-Site-Data"] = '"cache"'
    redirect_to root_path, notice: "You are now logged out", status: 303
  end

  def logout
    @session = authorize UserLogin.new(user: current_user, request: request)
    render layout: "blank"
  end
end
