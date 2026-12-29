# frozen_string_literal: true

class ApiKey < ApplicationRecord
  # Set to the current HTTP request when creating, updating, or destroying the API key.
  attr_accessor :request

  # XXX Not used until the column is added in production.
  self.ignored_columns += [:expires_at]

  attribute :permitted_ip_addresses, :ip_address, array: true
  attribute :last_ip_address, :ip_address
  attribute :key, default: -> { ApiKey.generate_key }

  # Hide the key in `inspect` and exception messages. It isn't caught by config.filter_parameters because it's not named `api_key`.
  self.filter_attributes += [:key]

  # Encrypt keys so they can't be used if the database leaks. Deterministic encryption lets us look keys up with
  # `find_by(key:)`. Unencrypted keys from before this are still readable until script/fixes/145_encrypt_api_keys.rb
  # encrypts them.
  encrypts :key, deterministic: true, support_unencrypted_data: true

  array_attribute :permissions
  array_attribute :permitted_ip_addresses

  normalizes :permissions, with: ->(permissions) { permissions.compact_blank.uniq }
  normalizes :permitted_ip_addresses, with: ->(ips) { ips.compact_blank.sort.uniq }
  normalizes :name, with: ->(name) { name.to_s.unicode_normalize(:nfc).normalize_whitespace.strip }, apply_to_nil: true

  belongs_to :user

  validate :validate_max_api_keys, on: :create
  validate :validate_permissions, if: :permissions_changed?
  validate :validate_ip_addresses, if: -> { new_record? || permitted_ip_addresses_changed? }
  validates :key, uniqueness: true, if: :key_changed?
  validates :name, length: { maximum: 100 }, if: :name_changed?
  validates :name, visible_string: { allow_empty: true }, if: :name_changed?
  validates :permitted_ip_addresses, length: { maximum: 20 }, if: :permitted_ip_addresses_changed?

  after_create :send_creation_notice
  after_destroy :create_user_event
  after_save :create_user_event

  def self.search(params, current_user)
    q = search_attributes(params, current_user: current_user)
    q.apply_default_order(params)
  end

  # Keys look like the site's `api_key_prefix` + 32 random base62 characters + a 6 character checksum of the random part,
  # e.g. "dbru_kzkmKsTCRmgsPb9nR5PuLU3nfMEcvNtb2Ew1eo" on Danbooru. This is the same scheme as GitHub and npm tokens, so
  # secret scanners can match keys with `\bdbru_[0-9A-Za-z]{38}\b` and check the checksum to weed out false positives.
  def self.generate_key
    random = SecureRandom.alphanumeric(32)
    "#{Danbooru.config.api_key_prefix}#{random}#{checksum(random)}"
  end

  # @rbs string: String -- The random part of the key.
  # @rbs return: String -- The CRC32 of the string, as 6 base62 digits (0-9A-Za-z) padded with leading 0s, e.g.
  #   "2Ew1eo".
  def self.checksum(string)
    alphabet = [*"0".."9", *"A".."Z", *"a".."z"]
    Zlib.crc32(string).digits(62).reverse.map { |digit| alphabet[digit] }.join.rjust(6, "0")
  end

  # The key with everything but the prefix and the last 4 characters hidden, e.g. "dbru_…a1B2". This lets users tell
  # which key leaked, so they can revoke it, without showing the full key again after it's created.
  def masked_key #: String
    prefix = Danbooru.config.api_key_prefix
    "#{prefix if key.start_with?(prefix)}…#{key.last(4)}"
  end

  def validate_max_api_keys
    if user.api_keys.count >= 20
      errors.add(:base, "You can't have more than 20 API keys.")
    end
  end

  # Moderator API keys can read IPs, emails, and other private user data through any endpoint (e.g. with
  # `only=uploader[last_ip_addr]`), so they must be bound to IP addresses in case they're leaked.
  def validate_ip_addresses
    if missing_required_ip_restriction?
      errors.add(:permitted_ip_addresses, "can't be blank")
    end

    permitted_ip_addresses.each do |ip_addr|
      if ip_addr.broad_subnet?
        errors.add(:permitted_ip_addresses, "can't include IP address ranges larger than /24 for IPv4 or /48 for IPv6 (#{ip_addr})")
      end

      if ip_addr.is_local?
        errors.add(:permitted_ip_addresses, "can't include private IP address '#{ip_addr}'")
      end

      permitted_ip_addresses.without(ip_addr).each do |other_ip|
        if other_ip.in?([ip_addr])
          errors.add(:permitted_ip_addresses, "can't include overlapping IP address ranges (#{other_ip} is a subnet of #{ip_addr})")
          break
        end
      end
    end
  end

  # Tell the user when a key is created, so they notice if someone else got into their account and made one.
  def send_creation_notice
    user.send_account_change_notice("api_key_create", request)
    Dmail.create_automated(to: user, disable_email_notifications: true, title: "New API key created", body: <<~EOS)
      A new API key was created for your account.

      If this was you, you can safely ignore this message.

      If this wasn't you, someone else may have access to your account. Delete the key from "your API keys":#{Routes.api_keys_path}, "change your password":#{Routes.edit_user_password_path(user_id: user.id)}, and check "your account history":#{Routes.user_user_events_path(user)} for other activity.
    EOS
  end

  def create_user_event
    # The request will be nil when the user deactivates their account, which destroys all their API keys without logging events for each one.
    return if request.nil?

    if previously_new_record?
      UserEvent.create_from_request!(user, :api_key_create, request)
    elsif destroyed?
      UserEvent.create_from_request!(user, :api_key_delete, request)
    elsif saved_change_to_permissions? || saved_change_to_permitted_ip_addresses?
      UserEvent.create_from_request!(user, :api_key_update, request)
    end
  end

  concerning :PermissionMethods do
    def has_permission?(ip, controller, action)
      ip_permitted?(ip) && action_permitted?(controller, action)
    end

    def ip_permitted?(ip)
      return !ip_restriction_required? if permitted_ip_addresses.empty?
      permitted_ip_addresses.any? { |permitted_ip| ip.in?(permitted_ip) }
    end

    # True if the key can't be used unless it's restricted to certain IP addresses.
    def ip_restriction_required? #: bool
      user.is_moderator?
    end

    # True if the key is unusable because it's a moderator key without any IP addresses.
    def missing_required_ip_restriction? #: bool
      ip_restriction_required? && permitted_ip_addresses.empty?
    end

    def action_permitted?(controller, action)
      return true if permissions.empty?

      permissions.include?("#{controller}:#{action}")
    end

    def validate_permissions
      invalid_permissions = permissions - ApiKey.permissions_list

      # Don't list every invalid permission, so a huge list doesn't make a huge error message.
      if invalid_permissions.size > 10
        errors.add(:permissions, "has #{invalid_permissions.size} invalid permissions")
      else
        invalid_permissions.each do |permission|
          errors.add(:permissions, "can't allow invalid permission '#{permission.truncate(100)}'")
        end
      end
    end

    class_methods do
      extend Memoist

      # Every API endpoint that API keys can use, as "controller:action" permissions.
      def permissions_list #: Array[String]
        routes_by_permission.keys.sort
      end

      # The permissions for endpoints that only read data. These are GET endpoints, except for HTML form pages and
      # account pages that show private data or change state.
      def read_permissions #: Array[String]
        # GET actions that are HTML forms (e.g. /posts/new, /posts/:id/edit), or that change state (logout, verify, redeem).
        non_read_actions = %w[new edit logout verify redeem confirm_password]
        # Pages that show the user's own private account data, like their emails or purchases.
        account_controllers = %w[emails password_resets settings upgrade_codes user_upgrades maintenance/user/email_notifications]

        routes_by_permission.select do |permission, routes|
          controller, action = permission.split(":")
          routes.all? { |route| route.verb == "GET" } && !action.in?(non_read_actions) && !controller.in?(account_controllers)
        end.keys
      end

      # The permission presets for the buttons in the API key form, by name.
      def presets #: Hash[String, Array[String]]
        {
          "Read-only" => read_permissions,
          # Everything needed to upload, search, and tag posts, including through upload apps with tag autocomplete.
          "Upload" => %w[uploads:create uploads:index uploads:show upload_media_assets:index upload_media_assets:show media_assets:index media_assets:show iqdb_queries:create iqdb_queries:show sources:show ai_tags:index artists:index artists:show artists:create posts:index posts:show posts:create posts:update tags:index autocomplete:index related_tags:show],
        }
      end

      private

      memoize def routes_by_permission
        routes = Rails.application.routes.routes.select do |route|
          controller = route.defaults[:controller]
          # Leave out actions that need the user to reenter their password, which can't be done with an API key.
          controller.present? && !route.internal && !"#{controller}_controller".camelize.safe_constantize.try(:requires_reauthentication?, route.defaults[:action])
        end

        routes.group_by { |route| "#{route.defaults[:controller]}:#{route.defaults[:action]}" }.freeze
      end
    end
  end
end
