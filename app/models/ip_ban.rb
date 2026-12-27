# frozen_string_literal: true

class IpBan < ApplicationRecord
  attribute :ip_addr, :ip_address
  dtext_attribute :reason, inline: true # defines :dtext_reason

  belongs_to :creator, class_name: "User"
  has_many :mod_actions, as: :subject, dependent: :destroy

  validate :validate_ip_addr
  validates :reason, visible_string: true, length: { maximum: 140 }, if: -> { new_record? || reason_changed? }
  validates :is_deleted, inclusion: { in: [true, false] }, if: :is_deleted_changed?

  after_save :create_mod_action

  deletable
  enum :category, {
    full: 0,
    partial: 100,
  }, suffix: "ban", validate: { if: -> { new_record? || category_changed? }}, default: :full

  def self.ip_matches(ip_addr)
    where("ip_addr >>= ?", ip_addr.to_s)
  end

  def self.hit!(category, ip_addr)
    ip_ban = active.where(category: category).ip_matches(ip_addr).first
    return false unless ip_ban

    IpBan.increment_counter(:hit_count, ip_ban.id, touch: [:last_hit_at])
    true
  end

  def self.search(params, current_user)
    q = search_attributes(params, current_user: current_user)

    case params[:order]
    when /\A(created_at|updated_at|last_hit_at)(?:_(asc|desc))?\z/
      column = arel_table[$1]
      order = ($2 == "asc") ? column.asc : column.desc
      q = q.order(order.nulls_last).order(id: :desc)
    else
      q = q.apply_default_order(params)
    end

    q
  end

  def create_mod_action
    if previously_new_record?
      ModAction.log("created ip ban for #{ip_addr}", :ip_ban_create, subject: self, user: creator)
    elsif is_deleted? == true && is_deleted_before_last_save == false
      ModAction.log("deleted ip ban for #{ip_addr}", :ip_ban_delete, subject: self, user: CurrentUser.user)
    elsif is_deleted? == false && is_deleted_before_last_save == true
      ModAction.log("undeleted ip ban for #{ip_addr}", :ip_ban_undelete, subject: self, user: CurrentUser.user)
    end
  end

  def validate_ip_addr
    if ip_addr.blank?
      errors.add(:ip_addr, "is invalid")
    elsif ip_addr.is_local?
      errors.add(:ip_addr, "must be a public address")
    elsif full_ban? && ip_addr.broad_subnet?
      errors.add(:ip_addr, "may not have a subnet bigger than /24 for IPv4 or /48 for IPv6")
    elsif partial_ban? && ip_addr.ipv4? && ip_addr.prefix < 8
      errors.add(:ip_addr, "may not have a subnet bigger than /8")
    elsif partial_ban? && ip_addr.ipv6? && ip_addr.prefix < 20
      errors.add(:ip_addr, "may not have a subnet bigger than /20")
    elsif new_record? && IpBan.active.where(category: category).ip_matches(ip_addr).exists?
      errors.add(:ip_addr, "is already banned")
    end
  end

  def self.available_includes
    [:creator]
  end
end
