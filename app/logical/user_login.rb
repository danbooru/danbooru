# frozen_string_literal: true

# Logs users in and out, and verifies their password and 2FA code before sensitive actions. See {SessionLoader} for how
# the current user is loaded from the session on each request.
#
# @see SessionsController
class UserLogin
  include ActiveModel::API

  attr_reader :session, :request, :ip_address

  # @rbs request: ActionDispatch::Request
  def initialize(request)
    @request = request
    @session = request.session
    @ip_address = Danbooru::IpAddress.parse(request.remote_ip)
  end

  # Attempt to log a user in with the given username and password. Records a
  # login attempt event and returns the user if successful.
  #
  # @rbs name_or_email: String -- The user's username or email address.
  # @rbs password: String -- the user's password
  # @rbs return: User? -- the user if the password was correct, otherwise nil
  # @raise [RateLimiter::RateLimitError] If the account has had too many login attempts.
  # @raise [User::PrivilegeError] If the IP is banned, unless the user is a moderator and the password is correct.
  def login(name_or_email, password)
    user = User.find_by_name_or_email(name_or_email)

    # Limit attempts per name or email, to stop password guessing from many IPs without revealing whether an
    # account exists. Skip it for non-proxy IPs the user has used before, so attackers can't lock them out.
    # Those are still limited by UserLoginPolicy.
    RateLimiter.new("sessions:login", [login_rate_limit_key(name_or_email)], rate: 1.0 / 5.minutes, burst: 10).limit! unless trusted_ip?(user)

    password_valid = user.present? ? user.authenticate_password(password) : User.verify_dummy_password?(password)

    # Check after the password, so the response doesn't reveal whether an email address belongs to a moderator.
    ip_ban_check!(password_valid ? user : nil)

    if password_valid
      # Don't allow approvers or inactive accounts to login from proxies, unless the user has 2FA enabled.
      if (user.is_approver? || user.last_logged_in_at.nil? || user.last_logged_in_at < 6.months.ago) && ip_address.is_proxy? && user.totp.nil?
        UserEvent.create_from_request!(user, :failed_login, request)
        errors.add(:base, "You cannot login from a proxy unless you have 2FA enabled")

        nil
      elsif user.totp.present?
        UserEvent.create_from_request!(user, :totp_login_pending_verification, request)

        user
      elsif user.must_verify_every_login? && !user.can_receive_email?(require_verified_email: false)
        UserEvent.create_from_request!(user, :failed_login, request)
        errors.add(:base, "Your account needs a working email address before you can log in. Contact the site staff to update it")

        nil
      # Don't let builders without 2FA log in from a new location when their email bounced, since they can't verify it.
      elsif user.is_builder? && user.email_address.present? && !user.email_address.is_deliverable? && !user.authorized_ip?(ip_address)
        UserEvent.create_from_request!(user, :failed_login, request)
        errors.add(:base, "New login location detected, but your email address can't receive mail. Log in from a location you've used before and update your email address, or contact the site staff")

        nil
      # Require email verification for users without 2FA who are logging in from a new location, if they're a builder or
      # their password was leaked, and for users who must enable 2FA after they log in.
      elsif user.can_receive_email?(require_verified_email: false) && !login_verified?(user) && (user.is_builder? || (Danbooru.config.mail_delivery_url.present? && PasswordValidator.breached?(password)))
        user_event = UserEvent.create_from_request!(user, :login_pending_verification, request)
        user.send_login_verification_email!(request, user_event)

        if user.must_verify_every_login?
          errors.add(:base, "Check your email to verify this login, then come back here and log in again")
        else
          errors.add(:base, "New login location detected. Check your email to verify this login, then come back here and log in again")
        end

        nil
      else
        login_user(user, :login)
        session[:insecure_password] = true if PasswordValidator.breached?(password)
        user
      end
    elsif user.nil?
      errors.add(:base, "Incorrect username or password")
      nil
    else
      UserEvent.create_from_request!(user, :failed_login, request)
      errors.add(:base, "Incorrect username or password")
      nil
    end
  end

  # Verify whether a user's 2FA code is correct after they have logged in with their password.
  #
  # @rbs user: User -- The user to authenticate.
  # @rbs code: String -- The user's 6-digit 2FA code, or their 8-digit backup code.
  # @rbs return: bool -- True if the 2FA code is correct, or false if it's incorrect.
  def verify_totp!(user, code)
    ip_ban_check!(user)
    user.limit_2fa_attempts!

    if user.verify_totp!(code)
      login_user(user, :totp_login)
      true
    elsif user.verify_backup_code!(code)
      login_user(user, :backup_code_login)
      true
    else
      UserEvent.create_from_request!(user, :totp_failed_login, request)
      false
    end
  end

  # Log a user in and create a new login session.
  #
  # @rbs user: User -- The user to log in.
  # @rbs event_category: Symbol -- The login event (:user_creation, :login, :totp_login, :backup_code_login).
  # @rbs return: LoginSession -- The new login session.
  def login_user(user, event_category)
    user.with_lock do
      time = Time.now.utc.inspect

      login_session = LoginSession.create!(user: user, session_id: session[:session_id], last_seen_at: time)
      UserEvent.create_from_request!(user, event_category, request, login_session: login_session)
      user.update!(last_logged_in_at: time, last_ip_addr: request.remote_ip)

      # Don't let a password confirmation from before the login carry over to the new user.
      session.delete(:last_authenticated_at)
      session.delete(:insecure_password)
      request.reset_csrf_token

      session[:user_id] = user.id
      session[:login_id] = login_session.login_id

      login_session
    end
  end

  # Verify a user's password and 2FA code. Used to confirm a user's password before sensitive actions like adding API
  # keys or changing the user's email.
  #
  # @rbs user: User -- The user to reauthenticate.
  # @rbs password: String -- The user's password.
  # @rbs verification_code: String? -- The user's 6-digit 2FA code, or their 8-digit backup code (if they have 2FA
  #   enabled).
  def reauthenticate(user, password, verification_code = nil)
    password_correct = user.authenticate_password(password)
    user.limit_2fa_attempts! if password_correct && user.totp.present?

    if !password_correct # wrong password
      UserEvent.create_from_request!(user, :failed_reauthenticate, request)
      errors.add(:password, "is incorrect")
      false
    elsif user.totp.blank? # right password and user doesn't have 2FA
      UserEvent.create_from_request!(user, :reauthenticate, request)
      session[:last_authenticated_at] = Time.now.utc.inspect
      session[:insecure_password] = PasswordValidator.breached?(password)
      true
    elsif user.verify_totp!(verification_code) # right password and right 2FA code
      UserEvent.create_from_request!(user, :totp_reauthenticate, request)
      session[:last_authenticated_at] = Time.now.utc.inspect
      true
    elsif user.verify_backup_code!(verification_code) # right password and right backup code
      UserEvent.create_from_request!(user, :backup_code_reauthenticate, request)
      session[:last_authenticated_at] = Time.now.utc.inspect
      true
    else # right password and wrong 2FA code or wrong backup code
      UserEvent.create_from_request!(user, :totp_failed_reauthenticate, request)
      errors.add(:verification_code, user.totp_code_error(verification_code))
      false
    end
  end

  # Log the current user out. Deletes their session cookie, invalidates their login session, and records a logout event.
  def logout(user)
    return if user.is_anonymous?

    user.with_lock do
      LoginSession.active.where(login_id: session[:login_id]).update_all(status: :logged_out, last_seen_at: Time.now.utc.inspect) if session[:login_id].present?
      UserEvent.create_from_request!(user, :logout, request)
      cleanup_cookies
      request.reset_csrf_token
    end
  end

  # Delete the keys set by `login_user` from the session cookie. Other keys, like the session ID, are kept.
  def cleanup_cookies #: void
    session.delete(:user_id)
    session.delete(:login_id)
    session.delete(:last_authenticated_at)
    session.delete(:insecure_password)
  end

  private

  # Moderators aren't affected by IP bans, so they can't be locked out by another moderator's IP ban.
  #
  # @rbs user: User? -- The user logging in, or nil if they don't exist or the password was wrong.
  # @raise [User::PrivilegeError] If the user isn't a moderator and their IP is banned.
  def ip_ban_check!(user)
    raise User::PrivilegeError if !user&.is_moderator? && IpBan.hit!(:full, request.remote_ip)
  end

  # Normalize and hash the submitted name or email so variants of the same identifier share one rate limit without
  # linking an email address to its account or storing raw login inputs in the database.
  #
  #: (String name_or_email) -> String
  def login_rate_limit_key(name_or_email)
    normalized = Danbooru::EmailAddress.canonicalize(name_or_email)&.to_s || User.normalize_name(name_or_email)
    "login/#{Digest::SHA256.hexdigest(normalized)}"
  end

  # @rbs user: User -- The user logging in. They don't have 2FA enabled.
  # @rbs return: bool -- True if the login doesn't need to be verified, or has already been verified.
  def login_verified?(user)
    return true if user.authorized_ip?(ip_address) && !user.must_verify_every_login?

    # Match the browser's session, not the IP, because the IP may have changed since the email was sent. Logging out
    # keeps the session ID, so ignore verifications from before the last login, so that each one only works once.
    return false if session[:session_id].blank?
    session_events = user.user_events.where(session_id: session[:session_id])
    verified_after = [15.minutes.ago, session_events.login.maximum(:created_at)].compact.max
    session_events.login_location_verified.exists?(created_at: verified_after..)
  end

  # @rbs return: bool -- True if the user has logged in from this IP's subnet before, and the IP isn't a proxy or Tor.
  def trusted_ip?(user)
    user.present? && user.authorized_ip?(ip_address) && !ip_address.is_proxy?
  end
end
