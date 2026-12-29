# frozen_string_literal: true

# Loads the current user from their session cookies or API key. Used by the
# ApplicationController to set the CurrentUser global early during the HTTP
# request cycle.
#
# @see ApplicationController#set_current_user
# @see CurrentUser
class SessionLoader
  include ActiveModel::API

  class AuthenticationFailure < StandardError; end

  attr_reader :session, :request, :ip_address, :params

  # Initialize the session loader.
  # @rbs request: ActionDispatch::Request
  def initialize(request)
    @request = request
    @session = request.session
    @ip_address = Danbooru::IpAddress.parse(request.remote_ip)
    @params = request.query_parameters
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
    # Those are still limited by SessionLoaderPolicy.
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
      # Don't let users with a leaked password log in from a new location when they can't verify it by email.
      elsif !login_verified?(user) && PasswordValidator.breached?(password)
        UserEvent.create_from_request!(user, :failed_login, request)
        errors.add(:base, "Your password has appeared in a data breach on another site, so you can only log in from locations you've logged in from before. Log in from one of them and change your password, or contact the site staff")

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

  # Sets the current user. Runs on each HTTP request. The user is set based on
  # their API key, their session cookie, or the signed user id param (used when
  # resetting a password from an magic email link)
  #
  # Also performs post-load actions, including updating the user's last login
  # timestamp, their last used IP, their timezone, their database timeout,
  # whether safe mode is enabled, their session cookie, and unbanning banned
  # users if their ban is expired.
  #
  # @see ApplicationController#set_current_user
  # @see CurrentUser
  def load
    CurrentUser.user = User.anonymous

    if has_api_authentication?
      load_session_for_api
    elsif session[:user_id]
      load_session_user
    end

    set_statement_timeout
    update_last_logged_in_at
    update_last_ip_addr
    set_time_zone
    set_safe_mode
    set_save_data_mode
    initialize_session_cookies
    CurrentUser.user.unban! if CurrentUser.user.ban_expired?
  ensure
    DanbooruLogger.add_session_attributes(request, session, CurrentUser.user)
  end

  # True if the current request has an API key.
  def has_api_authentication? #: bool
    request.authorization.present? || params.key?(:login) || params[:api_key].is_a?(String)
  end

  private

  # Moderators aren't affected by IP bans, so they can't be locked out by another moderator's IP ban.
  #
  # @rbs user: User? -- The user logging in, or nil if they don't exist.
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

  def set_statement_timeout
    ApplicationRecord.set_timeout(CurrentUser.user.statement_timeout)
  end

  # Sets the current API user based on either the `login` + `api_key` URL params,
  # or HTTP Basic Auth.
  def load_session_for_api
    # Don't allow API keys in HTML requests. Otherwise an attacker could send someone a link that logs them in as the
    # attacker, and turn self-XSS in the attacker's own account into XSS against the victim.
    if !request.format.symbol.in?([:json, :xml, :atom])
      raise AuthenticationFailure, "API keys can only be used in JSON, XML, or Atom requests"
    # Don't mix API keys with login sessions. API keys are for scripts, session cookies are for humans in the browser.
    elsif session[:user_id].present?
      raise AuthenticationFailure, "Requests can't include both an API key and a login cookie."
    elsif request.authorization
      authenticate_basic_auth
    elsif params[:login].present? && params[:api_key].present?
      raise AuthenticationFailure, "Invalid API key" if !params[:login].is_a?(String) || !params[:api_key].is_a?(String)
      authenticate_api_key(params[:login], params[:api_key])
    else
      raise AuthenticationFailure, "Missing `login` or `api_key`"
    end
  end

  # Sets the current API user based on the HTTP Basic Auth params.
  def authenticate_basic_auth
    credentials = ::Base64.decode64(request.authorization.split(" ", 2).last || "").force_encoding("UTF-8")
    raise AuthenticationFailure, "Invalid API key" if !credentials.valid_encoding? || credentials.include?("\0")

    login, api_key = credentials.split(":", 2)
    DanbooruLogger.add_attributes("param", login: login)
    authenticate_api_key(login, api_key)
  end

  # Sets the current user if their API key is valid.
  #
  #: (String name, String key) -> untyped
  # @raise AuthenticationFailure if the API key is invalid
  # @raise User::PrivilegeError if the API key doesn't have the required
  #   permissions for this endpoint
  def authenticate_api_key(name, key)
    user, api_key = User.find_by_name(name)&.authenticate_api_key(key)
    raise AuthenticationFailure, "Invalid API key" if user.blank?
    update_api_key(api_key)
    raise User::PrivilegeError if !api_key.has_permission?(request.remote_ip, request.params[:controller], request.params[:action])
    CurrentUser.user = user
  end

  # Set the current user based on the `user_id` session cookie.
  def load_session_user
    user = User.find_by_id(session[:user_id])
    return if user.nil?

    login_session = user.login_sessions.active.find_by(login_id: session[:login_id])

    # The login session was already ended by a logout or a password change, so just remove it from the cookie.
    if login_session.nil?
      cleanup_cookies
    elsif user.is_deleted? || user.is_system?
      logout(user)
    else
      CurrentUser.user = user
      login_session.update!(last_seen_at: Time.zone.now) if !login_session.last_seen_at&.after?(1.hour.ago)
    end
  end

  # Delete the keys set by `login_user` from the session cookie. Other keys, like the session ID, are kept.
  def cleanup_cookies
    session.delete(:user_id)
    session.delete(:login_id)
    session.delete(:last_authenticated_at)
    session.delete(:insecure_password)
  end

  def update_last_logged_in_at
    return if CurrentUser.is_anonymous?
    return if CurrentUser.last_logged_in_at && CurrentUser.last_logged_in_at > 1.hour.ago
    CurrentUser.user.update_attribute(:last_logged_in_at, Time.now)
  end

  def update_last_ip_addr
    return if CurrentUser.is_anonymous?
    return if CurrentUser.user.last_ip_addr == @request.remote_ip
    CurrentUser.user.update_attribute(:last_ip_addr, @request.remote_ip)
  end

  def update_api_key(api_key)
    ApiKey.where(id: api_key.id).update_all(uses: ApiKey.arel_table[:uses] + 1, last_used_at: Time.zone.now, last_ip_address: ip_address) # rubocop:disable Rails/SkipsModelValidations
  end

  def set_time_zone
    Time.zone = Time.find_zone(CurrentUser.user.time_zone)
  end

  def set_safe_mode
    safe_mode = request.host.in?(Danbooru.config.safe_mode_hostnames) || params[:safe_mode].to_s.truthy? || CurrentUser.user.enable_safe_mode?
    CurrentUser.safe_mode = safe_mode
  end

  # https://developer.mozilla.org/en-US/docs/Web/HTTP/Headers/Save-Data
  # https://www.keycdn.com/blog/save-data
  def set_save_data_mode
    save_data = params[:save_data] if params[:save_data].is_a?(String)
    CurrentUser.save_data = (save_data.presence || request.headers["Save-Data"].presence || "false").truthy?
  end

  def initialize_session_cookies
    session.options[:expire_after] = 20.years
    session[:started_at] ||= Time.now.utc.inspect
  end
end
