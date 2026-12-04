# frozen_string_literal: true

class ApiKey < ApplicationRecord
  # Set to the current HTTP request when creating, updating, or destroying the API key.
  attr_accessor :request

  attribute :permitted_ip_addresses, :ip_address, array: true
  attribute :last_ip_address, :ip_address

  # Hide the key in `inspect` and exception messages. It isn't caught by config.filter_parameters because it's not named `api_key`.
  self.filter_attributes += [:key]

  array_attribute :permissions
  array_attribute :permitted_ip_addresses

  normalizes :permissions, with: ->(permissions) { permissions.compact_blank.uniq }
  normalizes :permitted_ip_addresses, with: ->(ips) { ips.compact_blank.sort.uniq }
  normalizes :name, with: ->(name) { name.unicode_normalize(:nfc).normalize_whitespace.strip }

  belongs_to :user

  validate :validate_max_api_keys, on: :create
  validate :validate_permissions, if: :permissions_changed?
  validate :validate_ip_addresses, if: -> { new_record? || permitted_ip_addresses_changed? }
  validates :key, uniqueness: true, if: :key_changed?
  validates :name, length: { maximum: 100 }, if: :name_changed?
  validates :name, visible_string: { allow_empty: true }, if: :name_changed?
  validates :permitted_ip_addresses, length: { maximum: 20 }, if: :permitted_ip_addresses_changed?

  after_destroy :create_user_event
  after_save :create_user_event

  has_secure_token :key

  def self.search(params, current_user)
    q = search_attributes(params, current_user: current_user)
    q.apply_default_order(params)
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

    # @return [Boolean] True if the key can't be used unless it's restricted to certain IP addresses.
    def ip_restriction_required?
      user.is_moderator?
    end

    # @return [Boolean] True if the key is unusable because it's a moderator key without any IP addresses.
    def missing_required_ip_restriction?
      ip_restriction_required? && permitted_ip_addresses.empty?
    end

    def action_permitted?(controller, action)
      return true if permissions.empty?

      permissions.include?("#{controller}:#{action}")
    end

    def validate_permissions
      permissions.each do |permission|
        if !permission.in?(ApiKey.permissions_list)
          errors.add(:permissions, "can't allow invalid permission '#{permission}'")
        end
      end
    end

    class_methods do
      def permissions_list
        routes = Rails.application.routes.routes.select do |route|
          route.defaults[:controller].present? && !route.internal
        end

        routes.map do |route|
          "#{route.defaults[:controller]}:#{route.defaults[:action]}"
        end.uniq.sort
      end
    end
  end
end
