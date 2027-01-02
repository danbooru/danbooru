# frozen_string_literal: true

class User < ApplicationRecord
  extend Memoist

  class PrivilegeError < StandardError; end

  MAX_BLACKLIST_TAGS = 5_000
  MAX_BLACKLIST_RULES = 5_000
  MIN_PASSWORD_LENGTH = 8

  RECENTLY_PROMOTED_PERIOD = 24.hours

  module Levels
    ANONYMOUS = 0
    RESTRICTED = 10
    MEMBER = 20
    GOLD = 30
    PLATINUM = 31
    BUILDER = 32
    CONTRIBUTOR = 35
    APPROVER = 37
    MODERATOR = 40
    ADMIN = 50
    SUPERADMIN = 60
  end

  # Used for `before_action :<role>_only`. Must have a corresponding `is_<role>?` method.
  Roles = Levels.constants.map(&:downcase) + %i[banned]

  BOOLEAN_ATTRIBUTES = %w[
    is_banned
    _unused_has_mail
    receive_email_notifications
    _unused_always_resize_images
    _unused_enable_post_navigation
    new_post_navigation_layout
    enable_private_favorites
    _unused_enable_sequential_post_navigation
    _unused_hide_deleted_posts
    _unused_style_usernames
    _unused_enable_auto_complete
    show_deleted_children
    _unused_has_saved_searches
    _unused_can_approve_posts
    _unused_can_upload_free
    _unused_disable_categorized_saved_searches
    _unused_is_super_voter
    disable_tagged_filenames
    _unused_enable_recent_searches
    _unused_disable_cropped_thumbnails
    disable_mobile_gestures
    enable_safe_mode
    enable_desktop_mode
    disable_post_tooltips
    _unused_enable_recommended_posts
    _unused_opt_out_tracking
    _unused_no_flagging
    _unused_no_feedback
    requires_verification
    is_verified
    show_deleted_posts
  ]

  ACTIVE_BOOLEAN_ATTRIBUTES = BOOLEAN_ATTRIBUTES.grep_v(/unused/)

  # Personal preferences that are editable by the user, rather than internal flags. These will be cleared when the user deactivates their account.
  USER_PREFERENCE_BOOLEAN_ATTRIBUTES = ACTIVE_BOOLEAN_ATTRIBUTES - %w[is_banned requires_verification is_verified]

  DEFAULT_BLACKLIST = ["guro", "scat", "furry -rating:g"].join("\n")

  # The number of backup codes to generate for a user.
  MAX_BACKUP_CODES = 3

  # The number of digits in each backup code.
  BACKUP_CODE_LENGTH = 8

  attribute :id, :id
  attribute :created_at
  attribute :updated_at
  attribute :name
  attribute :level, default: Levels::MEMBER
  attribute :bcrypt_password_hash
  attribute :inviter_id
  attribute :last_logged_in_at, default: -> { Time.zone.now }
  attribute :last_forum_read_at, default: "1960-01-01 00:00:00"
  attribute :last_ip_addr, :ip_address
  attribute :comment_threshold, default: -8
  attribute :default_image_size, default: "large"
  attribute :favorite_tags
  attribute :blacklisted_tags, default: DEFAULT_BLACKLIST
  attribute :time_zone, default: "Eastern Time (US & Canada)"
  attribute :custom_style
  attribute :post_upload_count, default: 0
  attribute :post_update_count, default: 0
  attribute :note_update_count, default: 0
  attribute :unread_dmail_count, default: 0
  attribute :favorite_count, default: 0
  attribute :per_page, default: -> { Danbooru.config.posts_per_page.to_i.clamp(1, PostSets::Post::MAX_PER_PAGE) }
  attribute :theme, default: :auto
  attribute :upload_points, default: -> { Danbooru.config.initial_upload_points.to_i }
  attribute :bit_prefs, default: 0
  attribute :is_deleted, default: false

  has_bit_flags BOOLEAN_ATTRIBUTES, field: "bit_prefs"
  enum :theme, {
    auto: 0,
    light: 50,
    dark: 100,
    pumpkin_spice: 150,
    halloween_night: 200,
    candy_cane: 250,
    christmas_night: 300,
  }, suffix: true, validate: { if: -> { new_record? || theme_changed? }}

  attr_reader :password
  # request: The HTTP request, used during signup.
  # allow_insecure_password: If true, allow passwords that were in a data breach.
  attr_accessor :request, :allow_insecure_password

  normalizes :blacklisted_tags, with: ->(string) { string.to_s.lines.map(&:strip).join("\n").strip }
  normalizes :favorite_tags, with: ->(string) { string.normalize_whitespace.strip }
  normalizes :custom_style, with: ->(string) { string.normalize_whitespace.strip }

  after_initialize :initialize_attributes, if: :new_record?
  validates :blacklisted_tags, visible_string: { allow_empty: true }, length: { maximum: 100_000 }, if: :blacklisted_tags_changed?
  validates :favorite_tags, visible_string: { allow_empty: true }, length: { maximum: 10_000 }, if: :favorite_tags_changed?
  validates :custom_style, visible_string: { allow_empty: true }, length: { maximum: 40_000 }, if: :custom_style_changed?
  validates :name, user_name: true, on: :create
  validates :password, length: { minimum: MIN_PASSWORD_LENGTH }, if: -> { new_record? || bcrypt_password_hash_changed? }
  validates :default_image_size, inclusion: { in: %w[large original] }, if: -> { new_record? || default_image_size_changed? }
  validates :time_zone, length: { maximum: 100 }, if: -> { new_record? || time_zone_changed? }
  validate :validate_time_zone, if: -> { new_record? || time_zone_changed? }
  validates :per_page, numericality: { only_integer: true, in: 1..PostSets::Post::MAX_PER_PAGE, message: "must be a whole number between 1 and #{PostSets::Post::MAX_PER_PAGE}" }, if: -> { new_record? || per_page_changed? }
  validates :password, confirmation: { message: "Passwords don't match" }
  validates :comment_threshold, numericality: { only_integer: true, in: -100..5, message: "must be a whole number between -100 and 5" }, if: -> { new_record? || comment_threshold_changed? }
  validates :level, inclusion: { in: User::Levels.constants.map { |c| User::Levels.const_get(c) }}, if: :level_changed?
  validates :level, exclusion: { in: [User::Levels::ANONYMOUS] }, if: :level_changed?
  validates :password, password: true, if: -> { !allow_insecure_password && bcrypt_password_hash_changed? }
  validates(*ACTIVE_BOOLEAN_ATTRIBUTES, boolean: true)
  validate :validate_enable_private_favorites, on: :update
  validate :validate_blacklisted_tags, if: :blacklisted_tags_changed?
  validate :validate_favorite_tags, if: :favorite_tags_changed?
  validate :validate_custom_css, if: :custom_style_changed?

  before_save :recalculate_upload_points, if: :level_changed?
  before_create :promote_to_superadmin_if_first_user
  after_create :send_welcome_email
  after_create_commit :login_new_user

  has_many :artist_versions, foreign_key: :updater_id
  has_many :artist_commentary_versions, foreign_key: :updater_id
  has_many :bulk_update_requests
  has_many :comments, foreign_key: :creator_id
  has_many :comment_votes, dependent: :destroy
  has_many :wiki_page_versions, foreign_key: :updater_id
  has_many :feedback, class_name: "UserFeedback", dependent: :destroy
  has_many :forum_post_votes, dependent: :destroy, foreign_key: :creator_id
  has_many :forum_topic_visits, dependent: :destroy
  has_many :visited_forum_topics, through: :forum_topic_visits, source: :forum_topic
  has_many :moderation_reports, as: :model
  has_many :pool_versions, foreign_key: :updater_id
  has_many :posts, foreign_key: "uploader_id"
  has_many :post_appeals, foreign_key: :creator_id
  has_many :post_approvals, dependent: :destroy
  has_many :post_disapprovals, dependent: :destroy
  has_many :post_events, class_name: "PostEvent", foreign_key: :creator_id
  has_many :post_flags, foreign_key: :creator_id
  has_many :post_votes
  has_many :post_versions, foreign_key: :updater_id
  has_many :post_reactions, -> { post }, class_name: "Reaction", foreign_key: :creator_id
  has_many :bans, -> { order("bans.id desc") }
  has_many :received_upgrades, class_name: "UserUpgrade", foreign_key: :recipient_id, dependent: :destroy
  has_many :purchased_upgrades, class_name: "UserUpgrade", foreign_key: :purchaser_id, dependent: :destroy
  has_many :user_events, dependent: :destroy
  has_one :active_ban, -> { active }, class_name: "Ban"
  has_one :email_address, dependent: :destroy
  has_many :api_keys, dependent: :destroy
  has_many :note_versions, foreign_key: "updater_id"
  has_many :dmails, -> { order("dmails.id desc") }, foreign_key: "owner_id"
  has_many :saved_searches
  has_many :forum_topics, foreign_key: "creator_id"
  has_many :forum_posts, -> { order("forum_posts.created_at, forum_posts.id") }, foreign_key: "creator_id"
  has_many :user_name_change_requests, -> { order("user_name_change_requests.created_at desc") }
  has_many :favorite_groups, -> { order(name: :asc) }, foreign_key: :creator_id
  has_many :favorites
  has_many :ip_bans, foreign_key: :creator_id
  has_many :tag_aliases, foreign_key: :creator_id
  has_many :tag_implications, foreign_key: :creator_id
  has_many :uploads, foreign_key: :uploader_id, dependent: :destroy
  has_many :upload_media_assets, dependent: :destroy
  has_many :mod_actions, as: :subject, dependent: :destroy
  has_many :reactions, as: :model, dependent: :destroy
  has_many :site_credentials, foreign_key: :creator_id, dependent: :destroy
  has_many :login_sessions, dependent: :destroy
  belongs_to :inviter, class_name: "User", optional: true

  accepts_nested_attributes_for :email_address, reject_if: :all_blank, allow_destroy: true

  scope :admins, -> { where(level: Levels::ADMIN) }
  scope :banned, -> { bit_prefs_match(:is_banned, true) }

  scope :has_blacklisted_tag, ->(name) { where_regex(:blacklisted_tags, "(^| )[~-]?#{Regexp.escape(name)}( |$)", flags: "ni") }
  scope :has_private_favorites, -> { bit_prefs_match(:enable_private_favorites, true) }
  scope :has_public_favorites,  -> { bit_prefs_match(:enable_private_favorites, false) }

  deletable

  module BanMethods
    def unban!
      with_lock do
        update!(is_banned: bans.active.exists?)
      end
    end

    def ban_expired?
      is_banned? && active_ban.blank?
    end
  end

  concerning :NameMethods do
    class_methods do
      # Find the user who is currently using this name, or if nobody is, find the user(s) that have used this name in the past.
      def name_or_past_name_matches(name, current_user:)
        users = name_matches(name).load

        if users.one?
          users
        else
          past_name_matches(name, current_user:)
        end
      end

      # Find all users that have ever used this name, past or present.
      def any_name_matches(name, current_user:)
        # A UNION is faster than an OR for this query because the OR results in a full table scan.
        # name_matches(name).or(past_name_matches(name, current_user:))
        where_union(name_matches(name), past_name_matches(name, current_user:))
      end

      def name_matches(name)
        where("lower(name) = ?", normalize_name(name))
      end

      def past_name_matches(name, current_user:)
        where(id: UserNameChangeRequest.visible(current_user).where_iequals(:original_name, normalize_name(name)).select(:user_id))
      end

      def find_by_name_or_email(name_or_email)
        return nil if name_or_email.blank? || name_or_email.to_s.length > Danbooru::EmailAddress::MAX_LENGTH

        find_by_name(name_or_email) || find_by_email(name_or_email)
      end

      def find_by_name(name)
        name_matches(name).first
      end

      def normalize_name(name)
        name.to_s.downcase.strip.tr(" ", "_").to_s
      end
    end

    def pretty_name
      name.gsub(/([^_])_+(?=[^_])/, "\\1 \\2")
    end
  end

  concerning :ValidationMethods do
    def validate_time_zone
      return if errors.include?(:time_zone)

      errors.add(:time_zone, :invalid, message: "must be a recognized time zone. Choose one from the list.") unless Time.find_zone(time_zone)
    end

    # Only checked when the setting is turned on, so that users demoted from Gold keep their favorites private.
    def validate_enable_private_favorites
      if enable_private_favorites && !enable_private_favorites_was && !policy(self).can_enable_private_favorites?
        errors.add(:enable_private_favorites, "require a Gold account")
      end
    end

    def validate_blacklisted_tags
      if blacklisted_tags.to_s.lines.size > MAX_BLACKLIST_RULES
        errors.add(:blacklisted_tags, "can't have more than #{MAX_BLACKLIST_RULES} blacklist rules")
      end

      if blacklisted_tags.to_s.split.size > MAX_BLACKLIST_TAGS
        errors.add(:blacklisted_tags, "can't have more than #{MAX_BLACKLIST_TAGS} blacklisted tags")
      end
    end

    def validate_favorite_tags
      if favorite_tags.to_s.split.size > 1000
        errors.add(:favorite_tags, "can't have more than 1000 favorite tags")
      end
    end

    def name_errors
      UserNameValidator.new(attributes: [:name], skip_uniqueness: true).validate(self)
      errors
    end

    def name_invalid?
      name_errors.present?
    end
  end

  concerning :PasswordMethods do
    included do
      # The token includes a digest of the password salt, so it stops working once the password changes. The token
      # isn't encrypted, so it uses a digest instead of the salt itself.
      generates_token_for :password_reset, expires_in: 30.minutes do
        Digest::SHA256.hexdigest(BCrypt::Password.new(bcrypt_password_hash).salt).first(16)
      end
    end

    def password=(new_password)
      @password = new_password
      self.bcrypt_password_hash = BCrypt::Password.create(hash_password(new_password))
    end

    def request_password_reset!(request)
      with_lock do
        # Limit emails per account, so someone with many IPs can't flood the user's inbox. This is silent instead of
        # returning an error, so the limit doesn't reveal which accounts exist.
        limited = RateLimiter.new("password_resets:email", [cache_key], rate: 1.0 / 10.minutes, burst: 3).limited?

        if can_receive_email?(require_verified_email: false) && !is_system? && !limited
          UserMailer.with_request(request).password_reset(self).deliver_later
        end

        UserEvent.create_from_request!(self, :password_reset_request, request)
      end
    end

    def reset_password(new_password:, password_confirmation:, verification_code:, request:)
      limit_2fa_attempts! if totp.present?

      # Do this inside a lock so that the same verification code can't be used by two requests at once.
      with_lock do
        # Only use up the code if the password is changed, so the user can retry with the same code if the new password is invalid.
        totp_timestamp = totp&.verify(verification_code, after: totp_last_used_at)
        totp_verified = totp.blank? || totp_timestamp.present?

        if is_deleted?
          errors.add(:base, "You can't reset the password of a deleted account")
          false
        elsif is_system?
          errors.add(:base, "You can't reset the password of the system account")
          false
        elsif !totp_verified && !has_backup_code?(verification_code)
          UserEvent.create_from_request!(self, :totp_failed_reauthenticate, request)
          errors.add(:verification_code, totp_code_error(verification_code))
          false
        elsif update(password: new_password, password_confirmation: password_confirmation.to_s, totp_last_used_at: totp_timestamp || totp_last_used_at)
          UserEvent.create_from_request!(self, :password_reset, request)
          send_password_change_notice(request)
          login_sessions.active.find_each(&:revoke!)
          verify_backup_code!(verification_code) unless totp_verified
          true
        else
          false
        end
      end
    end

    def change_password(current_password:, new_password:, password_confirmation:, verification_code:, request:)
      password_correct = authenticate_password(current_password)
      limit_2fa_attempts! if password_correct && totp.present?

      unless password_correct
        UserEvent.create_from_request!(self, :failed_reauthenticate, request)
        errors.add(:current_password, "is incorrect")
        return false
      end

      # Do this inside a lock so that the same verification code can't be used by two requests at once.
      with_lock do
        totp_timestamp = totp&.verify(verification_code, after: totp_last_used_at)

        if totp.present? && totp_timestamp.nil?
          UserEvent.create_from_request!(self, :totp_failed_reauthenticate, request)
          errors.add(:verification_code, totp_code_error(verification_code))
          false
        elsif update(password: new_password, password_confirmation: password_confirmation.to_s, totp_last_used_at: totp_timestamp || totp_last_used_at)
          UserEvent.create_from_request!(self, :password_change, request)
          send_password_change_notice(request)
          login_sessions.active.where.not(login_id: request.session[:login_id]).find_each(&:revoke!)
          true
        else
          false
        end
      end
    end

    # Email the user when their password is changed or reset.
    #
    # @rbs request: ActionDispatch::Request -- The HTTP request.
    def send_password_change_notice(request)
      # Limit emails per account, so someone who signs up with another person's address can't flood their inbox.
      limited = RateLimiter.new("password_changes:email", [cache_key], rate: 1.0 / 10.minutes, burst: 3).limited?
      UserMailer.with_request(request).password_change_notice(self).deliver_later unless limited
    end
  end

  concerning :AuthenticationMethods do
    class_methods do
      # @rbs password: String -- The password to hash.
      # @rbs return: String -- The pre-bcrypt SHA1 digest of the password.
      def hash_password(password)
        Digest::SHA1.hexdigest("choujin-steiner--#{password}--")
      end
    end

    delegate :hash_password, to: :class

    # @rbs return: [User, ApiKey] | bool -- Return a (User, ApiKey) pair if the API key is correct, or false if it
    #   isn't.
    def authenticate_api_key(key)
      return false if is_deleted? || is_system?
      # XXX The second lookup finds keys stored before they were encrypted. It uses raw SQL so the key isn't encrypted
      # before it's compared. Remove it once script/fixes/145_encrypt_api_keys.rb has run.
      api_key = api_keys.find_by(key: key) || api_keys.find_by("api_keys.key = ?", key)
      api_key.present? && ActiveSupport::SecurityUtils.secure_compare(api_key.key, key) && [self, api_key]
    end

    # @rbs return: bool -- True if the password is correct and the user is allowed to log in with it.
    def authenticate_password(password)
      if is_anonymous?
        # Hash the password anyway, so failed logins for nonexistent accounts take the same time as real ones.
        BCrypt::Password.create(hash_password(password))
        false
      else
        password_correct = BCrypt::Password.new(bcrypt_password_hash) == hash_password(password)
        password_correct && !is_deleted? && !is_system?
      end
    end
  end

  concerning :LoginVerificationMethods do
    extend Memoist

    # @rbs ip_addr: Danbooru::IpAddress -- The IP address or subnet to check.
    # @rbs return: bool -- True if this IP address or subnet has been used by this account before.
    def authorized_ip?(ip_addr)
      user_events.authorized.exists?(["ip_addr <<= ?", ip_addr.subnet.to_s])
    end

    # Send the user a login verification email when they have to verify a login.
    #
    # @rbs request: ActionDispatch::Request -- The HTTP request of the login attempt that triggered this email.
    # @rbs user_event: UserEvent -- The user event that triggered this email.
    def send_login_verification_email!(request, user_event)
      # Limit emails per account, so someone with the password and many IPs can't flood the user's inbox.
      limited = RateLimiter.new("login_verifications:email", [cache_key], rate: 1.0 / 10.minutes, burst: 3).limited?

      if can_receive_email?(require_verified_email: false) && !limited
        UserMailer.with_request(request).login_verification(user_event).deliver_later
      end
    end
  end

  concerning :SockpuppetMethods do
    # @rbs viewer: User -- The user viewing the accounts. Only accounts visible to them are returned.
    # @rbs return: Hash[Symbol, Hash[untyped, untyped]] -- A hash of users that share session IDs or IP addresses with
    #   this user.
    def sockpuppet_accounts(viewer, limit: 100)
      shared_session_ids = UserEvent.visible(viewer).shared_session_ids_for(self).limit(limit).includes(:user)
      shared_ip_addresses = UserEvent.visible(viewer).shared_ip_addresses_for(self).limit(limit).includes(:user, :ip_geolocation)
      events = (shared_session_ids + shared_ip_addresses).take(limit).uniq(&:user_id)

      session_events, ip_events = events.partition { |event| event.has_attribute?(:session_id) }
      events_by_session = session_events.group_by(&:session_id)
      events_by_subnet = ip_events.group_by { |event| event.ip_addr.subnet }

      {
        session_ids: events_by_session.transform_values { |events| events.map(&:user) },
        ip_addresses: events_by_subnet.transform_values { |events| events.map(&:user) },
        ip_geolocations: events_by_subnet.transform_values { |events| events.map(&:ip_geolocation).find { |ip| ip&.city.present? && ip&.country.present? } },
      }
    end
  end

  concerning :TOTPMethods do
    extend Memoist

    # Return a 2FA code verifier if the user has 2FA enabled, or nil if 2FA is not enabled.
    memoize def totp #: TOTP?
      TOTP.new(totp_secret, username: name) if totp_secret.present?
    end

    # Add a secret to enable 2FA, or delete it to disable 2FA, or change it to use new 2FA codes.
    #
    # @rbs secret: String -- The base32-encoded secret.
    # @rbs request: ActionDispatch::Request -- The HTTP request.
    # @rbs last_used_at: Time? -- The time of the code used to confirm the new secret, so it can't be used again.
    def update_totp_secret!(secret, request:, last_used_at: nil)
      with_lock do
        update!(totp_secret: secret, totp_last_used_at: last_used_at)
        flush_cache # clear memoized totp

        if secret.nil?
          UserEvent.create_from_request!(self, :totp_disable, request)
          send_account_change_notice("totp_disable", request)
          update!(backup_codes: nil)
        else
          UserEvent.create_from_request!(self, totp_secret_before_last_save.nil? ? :totp_enable : :totp_update, request)
          send_account_change_notice("totp_update", request) unless totp_secret_before_last_save.nil?
          generate_backup_codes!(request)
          login_sessions.active.where.not(login_id: request.session[:login_id]).find_each(&:revoke!)
        end
      end
    end

    # Check whether the given 2FA code or backup code is correct, and use it up if it is. Limits the number of attempts.
    #
    # @rbs code: String? -- The 6-digit 2FA code, or an 8-digit backup code.
    # @rbs return: (:totp | :backup_code)? -- The kind of code it was, or nil if it was incorrect.
    # @raise [RateLimiter::RateLimitError] If the account has made too many attempts.
    def verify_2fa!(code)
      limit_2fa_attempts!

      if verify_totp!(code)
        :totp
      elsif verify_backup_code!(code)
        :backup_code
      end
    end

    # Check whether the given 2FA code is correct. Each code can only be used once, and codes older than the last used
    # code are rejected. The check is done inside a lock so the same code can't be used by two requests at once.
    #
    # @rbs code: String -- The 6-digit 2FA code.
    # @rbs return: bool -- True if the code was correct and hasn't been used before, false otherwise.
    def verify_totp!(code)
      with_lock do
        timestamp = totp&.verify(code, after: totp_last_used_at)
        next false if timestamp.nil?

        update!(totp_last_used_at: timestamp)
        true
      end
    end

    # The error message for a rejected 2FA code. Tells the user when a correct code was rejected because it was already
    # used, for example when they log in and then have to re-enter their password within the same 30 seconds.
    #
    # @rbs code: String -- The 6-digit 2FA code.
    # @rbs return: String -- The error message.
    def totp_code_error(code)
      timestamp = totp&.verify(code)

      if timestamp.present? && totp_last_used_at.present? && timestamp <= totp_last_used_at
        "has already been used. Wait for the next code and try again"
      else
        "is incorrect"
      end
    end

    # True if the user can't use the site without enabling 2FA.
    def requires_2fa? #: bool
      is_approver? && Danbooru.config.require_2fa_for_approvers?.to_s.truthy?
    end

    # True if the user has to verify every login by email, even from a known location, because they must enable 2FA but
    # haven't yet, and whoever logs in first gets to set it up. False if the site can't send email, since then nobody
    # could verify their login.
    def must_verify_every_login? #: bool
      requires_2fa? && !has_2fa? && Danbooru.config.mail_delivery_url.present?
    end

    # True if the user has 2FA enabled.
    def has_2fa? #: bool
      totp_secret.present?
    end

    private

    # Limit 2FA code attempts per account, so codes can't be brute forced by spreading guesses across many IPs.
    #
    # @raise [RateLimiter::RateLimitError] If the account has made too many attempts.
    def limit_2fa_attempts!
      RateLimiter.build(action: "users:verify_2fa", user: self, rate: 1.0 / 10.minutes, burst: 10).limit!
    end
  end

  concerning :BackupCodeMethods do
    # Check whether the given backup code is correct. If it is, remove it and generate a new backup code.
    #
    #: (String backup_code) -> bool
    def verify_backup_code!(backup_code)
      with_lock do
        next false unless has_backup_code?(backup_code)

        update!(backup_codes: backup_codes.without(backup_code.to_s.strip.to_i) + [generate_backup_code])
        true
      end
    end

    # Return true if the given backup code is correct.
    def has_backup_code?(backup_code)
      return false unless backup_code.to_s.strip.match?(/\A[0-9]+\z/)
      backup_codes.to_a.include?(backup_code.to_s.strip.to_i)
    end

    # Generate a new set of backup codes.
    #
    # @rbs request: ActionDispatch::Request? -- The HTTP request.
    # @rbs max_codes: Integer -- The number of backup codes to generate.
    # @rbs length: Integer -- The number of digits in each backup code.
    def generate_backup_codes!(request = nil, max_codes: MAX_BACKUP_CODES, length: BACKUP_CODE_LENGTH)
      with_lock do
        update!(backup_codes: max_codes.times.map { generate_backup_code(length) })
        UserEvent.create_from_request!(self, :backup_code_generate, request) if request.present?
      end
    end

    def generate_backup_code(length = BACKUP_CODE_LENGTH)
      SecureRandom.rand(10**length)
    end

    def send_backup_code!(current_user)
      with_lock do
        if backup_codes.blank?
          errors.add(:base, "doesn't have backup codes")
        elsif email_address.blank?
          errors.add(:base, "doesn't have an email address")
        elsif !email_address.is_deliverable?
          errors.add(:base, "has an undeliverable email address")
        else
          UserMailer.send_backup_code(self).deliver_later
          ModAction.log("sent backup code to user ##{id}", :backup_code_send, subject: self, user: current_user)
        end
      end
    end
  end

  module LevelMethods
    extend ActiveSupport::Concern

    module ClassMethods
      # The site owner is the first superadmin by ID.
      def owner
        User.where(level: Levels::SUPERADMIN).first!
      end

      def system
        name_matches(Danbooru.config.system_user).first!
      end

      def anonymous
        user = User.new(name: "Anonymous", level: Levels::ANONYMOUS, created_at: Time.zone.now)
        user.freeze.readonly!
        user
      end

      def level_hash
        {
          "Restricted" => Levels::RESTRICTED,
          "Member" => Levels::MEMBER,
          "Gold" => Levels::GOLD,
          "Platinum" => Levels::PLATINUM,
          "Builder" => Levels::BUILDER,
          "Contributor" => Levels::CONTRIBUTOR,
          "Approver" => Levels::APPROVER,
          "Moderator" => Levels::MODERATOR,
          "Admin" => Levels::ADMIN,
          "Superadmin" => Levels::SUPERADMIN,
        }
      end

      def level_string(value)
        level_hash.key(value)
      end
    end

    def promote_to!(new_level, promoter = CurrentUser.user)
      UserPromotion.new(self, promoter, new_level).promote!
    end

    def promote_to_superadmin_if_first_user
      return if Rails.env.test?

      if name != Danbooru.config.system_user && !User.exists?(level: Levels::SUPERADMIN)
        self.level = Levels::SUPERADMIN
      end
    end

    # True if this is the system account used for automated actions. It can't be logged into.
    def is_system? #: bool
      name == Danbooru.config.system_user
    end

    def level_string_was
      level_string(level_was)
    end

    def level_string(value = nil)
      User.level_string(value || level)
    end

    def is_anonymous?
      level == Levels::ANONYMOUS
    end

    def is_restricted?
      level == Levels::RESTRICTED
    end

    def recently_verified_account?
      user_events.account_verification.exists?(created_at: RECENTLY_PROMOTED_PERIOD.ago..)
    end

    def is_member?
      level >= Levels::MEMBER
    end

    def is_gold?
      level >= Levels::GOLD
    end

    def is_platinum?
      level >= Levels::PLATINUM
    end

    def is_builder?
      level >= Levels::BUILDER
    end

    def is_contributor?
      level >= Levels::CONTRIBUTOR
    end

    def is_approver?
      level >= Levels::APPROVER
    end

    def is_moderator?
      level >= Levels::MODERATOR
    end

    def is_admin?
      level >= Levels::ADMIN
    end

    def is_superadmin?
      level >= Levels::SUPERADMIN
    end
  end

  concerning :UploadMethods do
    def recalculate_upload_points
      if new_record? && level >= Levels::CONTRIBUTOR
        self.upload_points = Danbooru.config.maximum_upload_points.to_i
      elsif new_record? && level < Levels::CONTRIBUTOR
        self.upload_points = Danbooru.config.initial_upload_points.to_i
      elsif level >= Levels::CONTRIBUTOR && level_was < Levels::CONTRIBUTOR
        self.upload_points = upload_limit.recalculated_upload_points
      elsif level < Levels::CONTRIBUTOR && level_was >= Levels::CONTRIBUTOR
        self.upload_points = upload_limit.recalculated_upload_points
      end
    end
  end

  concerning :EmailMethods do
    class_methods do
      # @rbs email_address: String
      def find_by_email(email_address)
        normalized_address = Danbooru::EmailAddress.canonicalize(email_address)
        return nil if normalized_address.blank?

        User.joins(:email_address).find_by(email_address: { normalized_address: normalized_address.to_s })
      end
    end

    def can_receive_email?(require_verified_email: true)
      email_address.present? && email_address.is_deliverable? && (email_address.is_verified? || !require_verified_email)
    end

    # Email the user when their 2FA is changed or disabled, or an API key is created.
    #
    # @rbs change: String -- What changed. One of the keys in `UserMailer::ACCOUNT_CHANGES`.
    # @rbs request: ActionDispatch::Request? -- The HTTP request.
    def send_account_change_notice(change, request = nil)
      return unless can_receive_email?(require_verified_email: false)

      # Limit each type of change separately, so creating many API keys can't hide 2FA being disabled.
      limited = RateLimiter.new("account_changes:#{change}:email", [cache_key], rate: 1.0 / 10.minutes, burst: 3).limited?
      UserMailer.with_request(request).account_change_notice(self, change).deliver_later unless limited
    end
  end

  concerning :BlacklistMethods do
    class_methods do
      def rewrite_blacklists!(old_name, new_name)
        has_blacklisted_tag(old_name).find_each do |user|
          user.with_lock do
            user.rewrite_blacklist(old_name, new_name)
            user.save!(validate: false)
          end
        end
      end
    end

    def rewrite_blacklist(old_name, new_name)
      blacklisted_tags.gsub!(/(?:^| )([-~])?#{Regexp.escape(old_name)}(?: |$)/i) { " #{$1}#{new_name} " }
    end

    # The list of blacklist rules. Each line in the blacklist is a rule.
    def blacklist_rules #: Array[String]
      blacklisted_tags.to_s.downcase.gsub(/(?<=rating:)[\w,]+/) { |ratings| ratings.split(",").map(&:first).join(",") }.lines.map(&:strip).compact_blank
    end
  end

  module ForumMethods
    def has_forum_been_updated?
      return false unless is_gold?
      topics = ForumTopic.visible(self).active
      updated_topics = topics.where.not(id: forum_topic_visits.ignored.select(:forum_topic_id))
      updated_topics = updated_topics.where("forum_topics.updated_at > ?", last_forum_read_at) if last_forum_read_at.present?
      updated_topics.exists? || topics.exists?(id: forum_topic_visits.unread.select(:forum_topic_id))
    end
  end

  concerning :LimitMethods do
    class_methods do
      # @rbs skip
      def statement_timeout(level)
        if Rails.env.local?
          60_000
        elsif level >= User::Levels::GOLD
          9_000
        else
          3_000
        end
      end

      # @rbs skip
      def page_limit(level)
        if level >= User::Levels::GOLD
          5000
        else
          1000
        end
      end

      # @rbs skip
      def tag_query_limit(level)
        if level >= User::Levels::GOLD
          Float::INFINITY
        elsif level == User::Levels::ANONYMOUS
          2
        else
          3
        end
      end

      # @rbs skip
      def favorite_group_limit(level)
        if level >= User::Levels::GOLD
          Float::INFINITY
        else
          10
        end
      end

      # @rbs skip
      def max_saved_searches(level)
        if level >= User::Levels::BUILDER
          Float::INFINITY
        elsif level >= User::Levels::GOLD
          1_000
        else
          250
        end
      end

      # regen this amount per second
      # @rbs skip
      def api_regen_multiplier(level)
        if level >= User::Levels::GOLD
          4
        else
          1
        end
      end
    end

    def max_saved_searches
      User.max_saved_searches(level)
    end

    def is_flag_limited?
      post_flags.active.count >= flag_limit
    end

    def flag_limit
      if is_approver?
        Float::INFINITY
      else
        5
      end
    end

    def upload_limit
      @upload_limit ||= UploadLimit.new(self)
    end

    def page_limit
      User.page_limit(level)
    end

    def tag_query_limit
      User.tag_query_limit(level)
    end

    def favorite_group_limit
      User.favorite_group_limit(level)
    end

    def api_regen_multiplier
      User.api_regen_multiplier(level)
    end

    def statement_timeout
      User.statement_timeout(level)
    end
  end

  concerning :CountMethods do
    def wiki_page_version_count
      wiki_page_versions.count
    end

    def artist_version_count
      artist_versions.count
    end

    def artist_commentary_version_count
      artist_commentary_versions.count
    end

    def pool_version_count
      return nil unless PoolVersion.enabled?
      PoolVersion.for_user(id).count
    end

    def forum_post_count
      forum_posts.visible(CurrentUser.user).count
    end

    def comment_count
      comments.visible_for_search(:creator, CurrentUser.user).count
    end

    def commented_posts_count
      comments.visible_for_search(:creator, CurrentUser.user).distinct.count(:post_id)
    end

    def favorite_group_count
      favorite_groups.visible(CurrentUser.user).count
    end

    def appeal_count
      post_appeals.count
    end

    def flag_count
      post_flags.count
    end

    def positive_feedback_count
      feedback.undeleted.positive.count
    end

    def neutral_feedback_count
      feedback.undeleted.neutral.count
    end

    def negative_feedback_count
      feedback.undeleted.negative.count
    end

    def refresh_counts!
      self.class.without_timeout do
        User.where(id: id).update_all(
          post_upload_count: posts.count,
          post_update_count: post_versions.count,
          note_update_count: note_versions.count,
        )
      end
    end
  end

  concerning :CustomCssMethods do
    def custom_css
      CustomCss.new(custom_style)
    end

    def validate_custom_css
      return if errors[:custom_style].any? # Don't parse CSS that is too long.

      if !custom_css.valid?
        errors.add(:custom_style, "contains a syntax error. Validate it with https://codebeautify.org/cssvalidate")
      end
    end
  end

  concerning :SignupMethods do
    def send_welcome_email
      if request.present? && can_receive_email?(require_verified_email: false)
        UserMailer.with_request(request).welcome_user(self).deliver_later
      end
    end

    def login_new_user
      if request.present?
        UserLogin.new(user: self, request: request).create_login_session!(:user_creation)
      end
    end
  end

  module SearchMethods
    def search(params, current_user)
      q = search_attributes(params.except(:name), current_user: current_user)

      parsed = parse_search_params!(params, name: :string, name_matches: :string, any_name_matches: :string, name_or_past_name_matches: :string, min_level: :integer, max_level: :integer, is_banned: :boolean)
      name = parsed[:name] || parsed[:name_matches]

      if name
        q = q.where_ilike(:name, normalize_name(name))
      end

      if parsed[:any_name_matches]
        q = q.any_name_matches(parsed[:any_name_matches], current_user:)
      end

      if parsed[:name_or_past_name_matches]
        q = q.name_or_past_name_matches(parsed[:name_or_past_name_matches], current_user:)
      end

      if parsed[:min_level]
        q = q.where(level: parsed[:min_level]..)
      end

      if parsed[:max_level]
        q = q.where(level: ..parsed[:max_level])
      end

      if !parsed[:is_banned].nil?
        q = q.bit_prefs_match(:is_banned, parsed[:is_banned])
      end

      if params[:current_user_first].to_s.truthy? && !current_user.is_anonymous?
        q = q.order(Arel.sql("users.id = ? DESC", current_user.id))
      end

      case params[:order]
      when "name"
        q = q.order(name: :asc)
      when "post_upload_count"
        q = q.order(post_upload_count: :desc, id: :desc)
      when "note_count"
        q = q.order(note_update_count: :desc, id: :desc)
      when "post_update_count"
        q = q.order(post_update_count: :desc, id: :desc)
      else
        q = q.apply_default_order(params)
      end

      q
    end
  end

  include BanMethods
  include LevelMethods
  include ForumMethods
  extend SearchMethods

  def initialize_attributes
    self.new_post_navigation_layout = true
  end

  def dtext_shortlink(**_options)
    "<@#{name}>"
  end

  def reload(...)
    flush_cache # flush memoize cache
    super
  end

  def self.available_includes
    [:inviter, :bans]
  end

  memoize :name_errors
end
