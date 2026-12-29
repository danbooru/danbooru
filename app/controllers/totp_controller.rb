# frozen_string_literal: true

# This handles enabling, disabling, and updating 2FA settings for a user.
#
# See app/logical/totp.rb for the 2FA logic and app/controllers/session_controller.rb
# for the code for logging in using 2FA.
class TOTPController < ApplicationController
  respond_to :html, :xml, :json

  skip_before_action :require_2fa, :redirect_if_name_invalid?, only: [:edit, :update]
  requires_reauthentication only: [:edit, :update, :destroy]
  after_action :no_store

  def edit
    @user = authorize User.find(params[:user_id]), policy_class: TOTPPolicy
    @totp = TOTP.new(username: @user.name)

    respond_with(@totp)
  end

  def update
    @user = authorize User.find(params[:user_id]), policy_class: TOTPPolicy
    @totp = TOTP.from_signed_secret(params.expect(totp: [:signed_secret]).fetch(:signed_secret).to_s, username: @user.name)

    notice = nil

    # Do this inside a lock so that the same verification code can't be used by two requests at once.
    @user.with_lock do
      same_secret = ActiveSupport::SecurityUtils.secure_compare(@totp.secret, @user.totp_secret.to_s)

      if (timestamp = @totp.verify(params.dig(:totp, :verification_code), after: (@user.totp_last_used_at if same_secret)))
        notice = @user.totp.present? ? "Two-factor authentication updated" : "Two-factor authentication enabled"
        @user.update_totp_secret!(@totp.secret, request: request, last_used_at: timestamp)
        @totp = @user.totp
      else
        @totp.errors.add(:verification_code, @user.totp_code_error(params.dig(:totp, :verification_code)))
      end
    end

    respond_with(@totp, notice: notice, location: user_backup_codes_path(@user, continue: true))
  end

  def destroy
    @user = authorize User.find(params[:user_id]), policy_class: TOTPPolicy
    @user.update_totp_secret!(nil, request: request)

    respond_with(@totp, notice: "Two-factor authentication disabled", location: settings_path)
  end
end
