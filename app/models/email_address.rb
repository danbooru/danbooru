# frozen_string_literal: true

class EmailAddress < ApplicationRecord
  attr_accessor :request, :updater

  attribute :id, :id, limit: 8
  attribute :address
  attribute :normalized_address
  attribute :is_verified, default: false
  attribute :is_deliverable, default: true

  belongs_to :user, inverse_of: :email_address

  validates :address, presence: true, format: { message: "is invalid", with: Danbooru::EmailAddress::EMAIL_REGEX }, length: { maximum: 100 }, if: :address_changed?
  validates :normalized_address, presence: true, uniqueness: true
  validates :user_id, uniqueness: true
  validate :validate_deliverable, on: :deliverable

  after_destroy :create_mod_action
  after_destroy :notify_old_address
  after_save :create_mod_action, if: :saved_change_to_address?
  after_save :notify_old_address, if: :saved_change_to_address?
  after_save :update_email_address, if: -> { saved_change_to_address? || saved_change_to_is_verified?(to: false) || saved_change_to_is_deliverable?(to: true) }

  def address=(value)
    value = Danbooru::EmailAddress.correct(value)&.to_s || value
    self.normalized_address = Danbooru::EmailAddress.parse(value)&.canonicalized_address&.to_s || value
    self.is_verified = false
    self.is_deliverable = true
    super
  end

  def is_restricted?
    !Danbooru::EmailAddress.new(normalized_address).is_nondisposable?
  end

  def is_normalized?
    address == normalized_address
  end

  def self.restricted(restricted = true)
    domains = Danbooru::EmailAddress::NONDISPOSABLE_DOMAINS
    domain_regex = domains.map { |domain| Regexp.escape(domain) }.join("|")

    if restricted.to_s.truthy?
      where_not_regex(:normalized_address, "@(#{domain_regex})$")
    elsif restricted.to_s.falsy?
      where_regex(:normalized_address, "@(#{domain_regex})$")
    else
      all
    end
  end

  def self.search(params, current_user)
    q = search_attributes(params, current_user: current_user)

    q = q.restricted(parse_search_params!(params, is_restricted: :boolean)[:is_restricted])

    q.apply_default_order(params)
  end

  def validate_deliverable
    if Danbooru::EmailAddress.parse(address)&.undeliverable?
      errors.add(:address, "is invalid or does not exist")
    end
  end

  def verify!
    transaction do
      update!(is_verified: true)
      UserEvent.create_from_request!(user, :email_verification, request) if saved_change_to_is_verified?

      if user.is_restricted? && !is_restricted? && Danbooru.config.self_verification_enabled?.to_s.truthy?
        user.update!(level: User::Levels::MEMBER, is_verified: is_verified?)
        UserEvent.create_from_request!(user, :account_verification, request)
      end
    end
  end

  def update_email_address
    unless user.previously_new_record?
      UserMailer.with_request(request).email_change_confirmation(user).deliver_later
    end
  end

  # Tell the old address that it was changed or removed, in case the account was stolen. Not sent when there's no
  # updater, like when the address is removed because the account was deactivated.
  def notify_old_address
    old_address = destroyed? ? address : address_before_last_save
    old_deliverable = destroyed? ? is_deliverable? : is_deliverable_before_last_save
    return unless updater.present? && old_address.present? && old_deliverable

    UserMailer.with_request(request).email_change_notice(user, UserMailer.encrypt_address(old_address)).deliver_later
  end

  def create_mod_action
    return if user.previously_new_record?

    if user == updater
      UserEvent.create_from_request!(user, :email_change, request)
    elsif destroyed? && updater.present?
      ModAction.log("removed user ##{user.id}'s email #{address}", :email_address_update, subject: user, user: updater)
    elsif address_before_last_save.present? && updater.present?
      ModAction.log("changed user ##{user.id}'s email from #{address_before_last_save} to #{address}", :email_address_update, subject: user, user: updater)
    elsif updater.present?
      ModAction.log("changed user ##{user.id}'s email to #{address}", :email_address_update, subject: user, user: updater)
    end
  end

  # The token includes a digest of the address, so it stops working if the address changes. The token isn't encrypted,
  # so it uses a digest instead of the address itself.
  generates_token_for :verification, expires_in: 1.week do
    Digest::SHA256.hexdigest(address).first(16)
  end

  def verification_key
    generate_token_for(:verification)
  end

  def self.available_includes
    [:user]
  end
end
