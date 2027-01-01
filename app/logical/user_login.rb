# frozen_string_literal: true

# Logs users in and out, and verifies their password and 2FA code before sensitive actions. See {SessionLoader} for how
# the current user is loaded from the session on each request.
#
# * `login_with_password`: log in from the login page.
# * `login_with_totp`: finish logging in from the 2FA page.
# * `create_login_session!`: log in a user who is already verified, after they sign up or reset their password.
# * `reauthenticate`: confirm the current user's password before a sensitive action.
# * `logout`: log the current user out.
#
# `user` is the account being logged into, even if the password was wrong, or the anonymous user if there's no such
# account.
#
# @see SessionsController
class UserLogin
  include ActiveModel::API

  attr_reader :session, :request, :ip_address, :user

  # @rbs user: User -- The user to log in, log out, or reauthenticate. Anonymous if not known yet.
  # @rbs request: ActionDispatch::Request
  def initialize(user:, request:)
    @user = user
    @request = request
    @session = request.session
    @ip_address = Danbooru::IpAddress.parse(request.remote_ip)
  end

  # Log the user in with their password. Records a login attempt event.
  #
  # @rbs name_or_email: String -- The username or email address that was entered. Only used for rate limiting.
  # @rbs password: String -- The user's password.
  # @rbs return: Symbol -- :logged_in, :needs_totp, :needs_email_verification, or :failed. For the last two, `errors`
  #   has the message to show.
  # @raise [RateLimiter::RateLimitError] If the account has had too many login attempts.
  # @raise [User::PrivilegeError] If the IP is banned, unless the user is a moderator and the password is correct.
  def login_with_password(name_or_email, password)
    limit_login_attempts!(name_or_email)

    password_valid = user.authenticate_password(password)

    # Check after the password, so the response doesn't reveal whether an email address belongs to a moderator.
    ip_ban_check!(password_valid ? user : User.anonymous)

    if !password_valid
      refuse_login!("Incorrect username or password")
      status = :failed
    elsif user.totp.present?
      create_event!(:totp_login_pending_verification)
      status = :needs_totp
    elsif proxy_login_forbidden?
      refuse_login!("You cannot login from a proxy unless you have 2FA enabled")
      status = :failed
    elsif missing_required_email?
      refuse_login!("Your account needs a working email address before you can log in. Contact the site staff to update it")
      status = :failed
    elsif new_location_with_bounced_email?
      refuse_login!("New login location detected, but your email address can't receive mail. Log in from a location you've used before and update your email address, or contact the site staff")
      status = :failed
    elsif needs_email_verification?(password)
      send_login_verification!
      status = :needs_email_verification
    else
      create_login_session!(:login)
      session[:insecure_password] = true if PasswordValidator.breached?(password)
      status = :logged_in
    end

    status
  end

  # Log the user in with their 2FA code. The caller must check that they've already entered their password.
  #
  # @rbs code: String -- The user's 6-digit 2FA code, or their 8-digit backup code.
  # @rbs return: :logged_in | :totp_disabled | :failed -- Whether the user was logged in, no longer has 2FA enabled, or
  #   entered the wrong code.
  def login_with_totp(code)
    ip_ban_check!(user)

    case user.verify_2fa!(code)
    when :totp
      create_login_session!(:totp_login)
      :logged_in
    when :backup_code
      create_login_session!(:backup_code_login)
      :logged_in
    else
      create_event!(:totp_failed_login)

      if user.totp.blank? # 2FA was disabled after the user entered their password
        :totp_disabled
      else
        :failed
      end
    end
  end

  # Log in a user who has already been verified, and create a new login session.
  #
  # @rbs event_category: Symbol -- The login event (:user_creation, :login, :totp_login, :backup_code_login).
  # @rbs return: LoginSession -- The new login session.
  def create_login_session!(event_category)
    user.with_lock do
      time = Time.now.utc.inspect

      login_session = LoginSession.create!(user: user, session_id: session[:session_id], last_seen_at: time)
      create_event!(event_category, login_session: login_session)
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
  # @rbs password: String -- The user's password.
  # @rbs verification_code: String? -- The user's 6-digit 2FA code, or their 8-digit backup code (if they have 2FA
  #   enabled).
  def reauthenticate(password, verification_code = nil)
    if !user.authenticate_password(password)
      create_event!(:failed_reauthenticate)
      errors.add(:password, "is incorrect")
      false
    elsif user.totp.blank?
      confirm_password!(:reauthenticate)
      session[:insecure_password] = PasswordValidator.breached?(password)
      true
    else
      case user.verify_2fa!(verification_code)
      when :totp
        confirm_password!(:totp_reauthenticate)
        true
      when :backup_code
        confirm_password!(:backup_code_reauthenticate)
        true
      else
        create_event!(:totp_failed_reauthenticate)
        errors.add(:verification_code, user.totp_code_error(verification_code))
        false
      end
    end
  end

  # Log the current user out. Deletes their session cookie, invalidates their login session, and records a logout event.
  def logout
    return if user.is_anonymous?

    user.with_lock do
      LoginSession.active.where(login_id: session[:login_id]).update_all(status: :logged_out, last_seen_at: Time.now.utc.inspect) if session[:login_id].present?
      create_event!(:logout)
      cleanup_cookies
      request.reset_csrf_token
    end
  end

  # Delete the keys set by `create_login_session!` from the session cookie. Other keys, like the session ID, are kept.
  def cleanup_cookies #: void
    session.delete(:user_id)
    session.delete(:login_id)
    session.delete(:last_authenticated_at)
    session.delete(:insecure_password)
  end

  private

  # Record an event for the user, like a login or a failed login.
  #
  # @rbs category: Symbol -- The type of event.
  # @rbs return: UserEvent
  def create_event!(category, **options)
    UserEvent.create_from_request!(user, category, request, **options)
  end

  # Record a failed login, unless the account doesn't exist, and add the error to show the user.
  #
  #: (String message) -> void
  def refuse_login!(message)
    create_event!(:failed_login) unless user.is_anonymous?
    errors.add(:base, message)
  end

  # Email the user a link to verify this login, and add the message telling them to check their email.
  def send_login_verification! #: void
    user_event = create_event!(:login_pending_verification)
    user.send_login_verification_email!(request, user_event)

    if user.must_verify_every_login?
      errors.add(:base, "Check your email to verify this login, then come back here and log in again")
    else
      errors.add(:base, "New login location detected. Check your email to verify this login, then come back here and log in again")
    end
  end

  # Record that the user confirmed their password, so they can use pages that need it for a while.
  #
  # @rbs event_category: Symbol -- The type of event to record.
  # @rbs return: void
  def confirm_password!(event_category)
    create_event!(event_category)
    session[:last_authenticated_at] = Time.now.utc.inspect
  end

  # Moderators aren't affected by IP bans, so they can't be locked out by another moderator's IP ban.
  #
  # @rbs user: User -- The user logging in, or the anonymous user if they don't exist or the password was wrong.
  # @raise [User::PrivilegeError] If the user isn't a moderator and their IP is banned.
  def ip_ban_check!(user)
    raise User::PrivilegeError if !user.is_moderator? && IpBan.hit!(:full, request.remote_ip)
  end

  # Limit attempts per name or email, to stop password guessing from many IPs without revealing whether an account
  # exists. Skip it for non-proxy IPs the user has used before, so attackers can't lock them out. Those are still limited
  # by UserLoginPolicy.
  #
  # @rbs name_or_email: String -- The username or email address that was entered.
  # @rbs return: void
  # @raise [RateLimiter::RateLimitError] If the account has had too many login attempts.
  def limit_login_attempts!(name_or_email)
    return if trusted_ip?

    # Normalize and hash the name or email so variants of it share one rate limit, without linking an email address to
    # its account or storing raw login inputs in the database.
    normalized = Danbooru::EmailAddress.canonicalize(name_or_email)&.to_s || User.normalize_name(name_or_email)
    key = "login/#{Digest::SHA256.hexdigest(normalized)}"

    RateLimiter.new("sessions:login", [key], rate: 1.0 / 5.minutes, burst: 10).limit!
  end

  # Don't allow approvers or inactive accounts to login from proxies. Only used for users who don't have 2FA enabled.
  def proxy_login_forbidden? #: bool
    (user.is_approver? || user.last_logged_in_at.nil? || user.last_logged_in_at < 6.months.ago) && ip_address.is_proxy?
  end

  # True if the user has to verify every login by email, but doesn't have an email address that can receive mail.
  def missing_required_email? #: bool
    user.must_verify_every_login? && !user.can_receive_email?(require_verified_email: false)
  end

  # Don't let builders without 2FA log in from a new location when their email bounced, since they can't verify it.
  def new_location_with_bounced_email? #: bool
    user.is_builder? && user.email_address.present? && !user.email_address.is_deliverable? && !user.authorized_ip?(ip_address)
  end

  # Require email verification for users without 2FA who are logging in from a new location, if they're a builder or
  # their password was leaked, and for users who must enable 2FA after they log in.
  #
  #: (String password) -> bool
  def needs_email_verification?(password)
    return false if !user.can_receive_email?(require_verified_email: false) || login_verified?
    user.is_builder? || (Danbooru.config.mail_delivery_url.present? && PasswordValidator.breached?(password))
  end

  # Only used for users who don't have 2FA enabled.
  #
  # @rbs return: bool -- True if the login doesn't need to be verified, or has already been verified.
  def login_verified?
    return true if user.authorized_ip?(ip_address) && !user.must_verify_every_login?

    # Match the browser's session, not the IP, because the IP may have changed since the email was sent. Logging out
    # keeps the session ID, so ignore verifications from before the last login, so that each one only works once.
    return false if session[:session_id].blank?
    session_events = user.user_events.where(session_id: session[:session_id])
    verified_after = [15.minutes.ago, session_events.login.maximum(:created_at)].compact.max
    session_events.login_location_verified.exists?(created_at: verified_after..)
  end

  # @rbs return: bool -- True if the user has logged in from this IP's subnet before, and the IP isn't a proxy or Tor.
  def trusted_ip?
    user.authorized_ip?(ip_address) && !ip_address.is_proxy?
  end
end
