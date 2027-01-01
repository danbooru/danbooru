# frozen_string_literal: true

# Loads the current user from their session cookies or API key. Used by the
# ApplicationController to set the CurrentUser global early during the HTTP
# request cycle.
#
# @see ApplicationController#set_current_user
# @see CurrentUser
class SessionLoader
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
      UserLogin.new(user: User.anonymous, request: request).cleanup_cookies
    elsif user.is_deleted? || user.is_system?
      UserLogin.new(user: user, request: request).logout
    else
      CurrentUser.user = user
      login_session.update!(last_seen_at: Time.zone.now) if !login_session.last_seen_at&.after?(1.hour.ago)
    end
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
