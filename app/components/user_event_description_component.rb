# frozen_string_literal: true

# A sentence describing what happened in a user event, like "bkub changed their password."
class UserEventDescriptionComponent < ApplicationComponent
  MESSAGES = {
    "login" => "logged in.",
    "login_pending_verification" => "tried to login. Awaiting email verification.",
    "login_verification" => "verified a login.",
    "login_location_verified" => "can now login from this location.",
    "reauthenticate" => "reauthenticated.",
    "failed_login" => "had a failed login attempt.",
    "failed_reauthenticate" => "entered an incorrect password.",
    "logout" => "logged out.",
    "login_session_revoke" => "logged out another session.",
    "user_creation" => "created their account.",
    "user_deletion" => "deleted their account.",
    "user_undeletion" => "had their account undeleted.",
    "password_reset_request" => "had a password reset requested.",
    "password_reset" => "reset their password.",
    "password_change" => "changed their password.",
    "email_change" => "changed their email address.",
    "email_verification" => "verified their email address.",
    "account_verification" => "verified their account.",
    "totp_enable" => "enabled 2FA.",
    "totp_disable" => "disabled 2FA.",
    "totp_update" => "changed their 2FA secret.",
    "totp_login_pending_verification" => "entered their password. Awaiting 2FA verification.",
    "totp_login" => "logged in with 2FA.",
    "totp_reauthenticate" => "reauthenticated with 2FA.",
    "totp_failed_login" => "entered an incorrect 2FA code.",
    "totp_failed_reauthenticate" => "entered an incorrect 2FA code.",
    "backup_code_generate" => "generated new backup codes.",
    "backup_code_login" => "logged in with a backup code.",
    "backup_code_reauthenticate" => "reauthenticated with a backup code.",
    "api_key_create" => "created a new API key.",
    "api_key_update" => "updated an API key.",
    "api_key_delete" => "deleted an API key.",
  }.freeze

  attr_reader :user_event, :show_user

  # @rbs user_event: UserEvent -- The event to describe.
  # @rbs show_user: bool -- If true, start the sentence with a link to the user.
  # @rbs return: void
  def initialize(user_event:, show_user: true)
    super
    @user_event = user_event
    @show_user = show_user
  end

  def message #: String
    MESSAGES.fetch(user_event.category, "triggered an unknown event.")
  end
end
