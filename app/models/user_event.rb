# frozen_string_literal: true

# A UserEvent is used to track important events related to a user's account, such as signups, logins, password changes, etc.
# An event tracks the user's IP address, session ID, and user agent at the time of the event.

class UserEvent < ApplicationRecord
  extend Memoist

  self.ignored_columns += [:user_session_id]

  # Events that were performed by the user while logged in, for tracking the user's authorized IP addresses. This does not
  # include failed login attempts, password reset requests, or other events that may not have been performed by the user.
  AUTHORIZED_EVENTS = %i[
    login login_location_verified reauthenticate logout user_creation user_deletion user_undeletion
    password_reset password_change email_change email_verification totp_enable totp_update totp_disable
    totp_login totp_reauthenticate backup_code_generate backup_code_login backup_code_reauthenticate
    api_key_create api_key_update api_key_delete account_verification
  ]

  # Events that start a new login session.
  LOGIN_EVENTS = %i[login totp_login backup_code_login user_creation]

  attribute :id
  attribute :created_at
  attribute :updated_at
  attribute :user_id
  attribute :category
  attribute :ip_addr, :ip_address
  attribute :login_session_id, :md5
  attribute :session_id, :md5
  attribute :user_agent
  attribute :metadata

  belongs_to :user
  belongs_to :ip_geolocation, foreign_key: :ip_addr, primary_key: :ip_addr, optional: true
  belongs_to :login_session, primary_key: :login_id, inverse_of: :user_events, optional: true

  enum :category, {
    login: 0,                             # The user successfully logged in. Only used for users without 2FA enabled.
    login_pending_verification: 10,       # The user entered the correct password on the login page, but has to verify the login
                                          # by email. Only used for users with a valid email but without 2FA enabled.
    login_verification: 15,               # The user clicked the link in the email sent to verify their login.
                                          # Not an authorized event, so the network it was clicked from isn't trusted.
    login_location_verified: 16,          # The login location the user verified. Has the IP, session, and device of the
                                          # login, not of the device the user verified it from.
    reauthenticate: 25,                   # The user entered the correct password on the confirm password page. Only used for users without 2FA enabled.
    failed_login: 50,                     # The user entered an incorrect password on the login page, or the login was refused, for example because it was from a proxy.
    failed_reauthenticate: 75,            # The user entered an incorrect password on the confirm password page.
    logout: 100,
    login_session_revoke: 110,            # The user logged out one of their other sessions on the login sessions page.
                                          # Not an authorized event, so a stolen session can't make its network trusted.
    user_creation: 200,
    user_deletion: 300,
    user_undeletion: 310,
    password_reset_request: 400,          # The user requested a password reset email.
    password_reset: 450,                  # The user changed their password after requesting a password reset email.
    password_change: 500,                 # The user changed their password.
    email_change: 600,
    email_verification: 610,
    totp_enable: 700,                     # The user enabled 2FA.
    totp_update: 710,                     # The user changed their 2FA secret.
    totp_disable: 720,                    # The user disabled 2FA.
    totp_login_pending_verification: 730, # The user entered the correct password on the login page, but has not yet entered their 2FA code.
    totp_login: 740,                      # The user successfully entered their password and 2FA code on the login page.
    totp_reauthenticate: 745,             # The user successfully entered their password and 2FA code on the confirm password page.
    totp_failed_login: 750,               # The user entered the correct password, but an incorrect 2FA code or backup code on the login page.
    totp_failed_reauthenticate: 755,      # The user entered the correct password, but an incorrect 2FA code or backup code on the confirm password page.
    backup_code_generate: 800,            # The user generated new backup codes.
    backup_code_login: 840,               # The user successfully entered their password and backup code on the login page.
    backup_code_reauthenticate: 845,      # The user successfully entered their password and backup code on the confirm password page.
    api_key_create: 900,                  # The user created a new API key.
    api_key_update: 910,                  # The user changed the permissions of an API key.
    api_key_delete: 920,                  # The user deleted an API key.
    account_verification: 1010,           # The user's account was promoted from Restricted.
  }

  normalizes :user_agent, with: ->(user_agent) { user_agent.to_s.truncate(800, separator: " ", omission: " ...") }

  delegate :country, :city, :is_proxy?, to: :ip_geolocation, allow_nil: true

  scope :authorized, -> { where(category: AUTHORIZED_EVENTS) }

  concerning :SockpuppetMethods do
    class_methods do
      # @rbs return: UserEvent::ActiveRecord_Relation -- A list of user events that share a session ID with the given
      #   user.
      def shared_session_ids_for(user)
        session_ids = authorized.where(user: user).where.not(session_id: nil).distinct.pluck(:session_id)
        return none if session_ids.empty?

        authorized
          .where.not(user_id: user.id)
          .where(session_id: session_ids)
          .group([:session_id, :user_id])
          .select(:session_id, :user_id)
      end

      # @rbs return: UserEvent::ActiveRecord_Relation -- A list of user events that share an IP /24 or /64 subnet with
      #   the given user.
      def shared_ip_addresses_for(user)
        subnet = "network(set_masklen(user_events.ip_addr, CASE WHEN family(user_events.ip_addr) = 4 THEN 24 ELSE 64 END))"
        subnets = authorized.where(user: user).joins(:ip_geolocation).where(ip_geolocation: { is_proxy: false }).distinct.pluck(Arel.sql(subnet)).map(&:to_s)
        return none if subnets.empty?

        authorized
          .where.not(user_id: user.id)
          .where("#{subnet} IN (?)", subnets)
          .group([subnet, :ip_addr, :user_id])
          .select(Arel.sql("#{subnet} AS subnet, ip_addr, user_id"))
      end
    end
  end

  # Search for a user agent containing the given text, like `Windows`. Text with wildcards, like `curl*`, or in quotes has
  # to match the whole user agent.
  #
  # @rbs text: String
  # @rbs return: UserEvent::ActiveRecord_Relation
  def self.user_agent_matches(text)
    if text == '""'
      where(user_agent: [nil, ""])
    elsif text.match?(/\A".+"\z/)
      where(user_agent: text[1..-2])
    elsif text.include?("*")
      where_ilike(:user_agent, text)
    else
      where_ilike(:user_agent, "*#{text.escape_wildcards}*")
    end
  end

  def self.search(params, current_user)
    q = search_attributes(params, current_user: current_user)

    user_agent = parse_search_params!(params, user_agent_matches: :string)[:user_agent_matches]
    if user_agent.present? && Pundit.policy!(current_user, UserEvent).can_see_session?
      q = q.user_agent_matches(user_agent)
    end

    q.apply_default_order(params)
  end

  def self.available_includes
    [:user]
  end

  concerning :ConstructorMethods do
    class_methods do
      # @rbs user: User -- The user who performed the event, or the user whose account was affected by the event.
      # @rbs category: Symbol -- The event category, e.g. :login, :logout, :user_creation, etc.
      # @rbs request: ActionDispatch::Request -- The HTTP request that triggered the event.
      # @rbs login_session: LoginSession? -- The login session associated with the event. If not provided, it will be
      #   taken from the `login_id` session cookie.
      def create_from_request!(user, category, request, login_session: nil)
        # Don't record the login session of someone logged in as another user, like when they verify this user's login.
        login_session_id = login_session&.login_id || (request.session[:login_id] if request.session[:user_id] == user.id)
        ip_addr = request.remote_ip
        IpGeolocation.find_or_lookup!(ip_addr)

        create!(user: user, category: category, ip_addr: ip_addr, login_session_id: login_session_id, session_id: request.session[:session_id], user_agent: request.user_agent)
      end
    end
  end

  concerning :LoginVerificationMethods do
    included do
      # The token includes digests of the password salt and email address, so the link in the login verification email
      # stops working once either changes. The token isn't encrypted, so it uses digests instead of the values themselves.
      generates_token_for :login_verification, expires_in: 15.minutes do
        [
          Digest::SHA256.hexdigest(BCrypt::Password.new(user.bcrypt_password_hash).salt).first(16),
          Digest::SHA256.hexdigest(user.email_address&.address.to_s).first(16),
        ]
      end
    end

    #: () -> bool
    def login_verified?
      user.user_events.login_location_verified.exists?(ip_addr:, session_id:, created_at: created_at..)
    end

    # Verify the login that this event recorded. Authorizes the login's location, and records the
    # device that verified it.
    #
    # @rbs request: ActionDispatch::Request -- The request of the user who verified the login.
    # @rbs return: void
    def verify_login!(request)
      # Look up the IP first, so the lock isn't held during the HTTP request.
      IpGeolocation.find_or_lookup!(request.remote_ip)

      with_lock do
        next if login_verified?

        UserEvent.create_from_request!(user, :login_verification, request)
        UserEvent.create!(user:, category: :login_location_verified, ip_addr:, session_id:, user_agent:)
      end
    end
  end

  # The category, e.g. "login", or e.g. "unknown_1101" if the category isn't in the code.
  def category_name #: String
    category || "unknown_#{category_before_type_cast}"
  end

  memoize def parsed_user_agent
    Danbooru::UserAgent.new(user_agent)
  end
end
