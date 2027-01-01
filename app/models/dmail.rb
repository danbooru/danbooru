# frozen_string_literal: true

class Dmail < ApplicationRecord
  # Max wiki, external, forum, and embed links in a single dmail.
  MAX_LINKS = 1_000

  attr_accessor :disable_email_notifications

  # defines :dtext_body
  dtext_attribute :body, media_embeds: { max_embeds: 5, max_tag_request_embeds: DText::MAX_TAG_REQUEST_EMBEDS, max_large_emojis: 5, max_small_emojis: 100, max_video_size: 1.megabyte, sfw_only: true }

  normalizes :title, :body, with: ->(text) { text.to_s.unicode_normalize(:nfc).normalize_whitespace.strip }

  validates :title, visible_string: true, length: { maximum: 200 }, if: -> { new_record? || title_changed? }
  validates :body, visible_string: true, length: { maximum: 50_000 }, if: -> { new_record? || body_changed? }
  validates :body, dtext: { max_links: MAX_LINKS, unless: :is_automated? }, if: :body_changed?
  validates :is_read, inclusion: { in: [true, false] }, if: :is_read_changed?
  validates :is_deleted, inclusion: { in: [true, false] }, if: :is_deleted_changed?

  validates :to_id, numericality: { only_integer: true, allow_nil: true }, if: :to_id_changed?

  belongs_to :owner, class_name: "User"
  belongs_to :to, class_name: "User"
  belongs_to :from, class_name: "User"
  has_many :moderation_reports, as: :model, dependent: :destroy

  after_destroy :update_unread_dmail_count
  after_save :update_unread_dmail_count
  after_commit :send_email, on: :create

  deletable

  scope :read, -> { where(is_read: true) }
  scope :unread, -> { where(is_read: false) }
  scope :sent, -> { where("dmails.owner_id = dmails.from_id") }
  scope :received, -> { where("dmails.owner_id = dmails.to_id") }

  module AddressMethods
    def to_name=(name)
      self.to = User.find_by_name(name)
    end
  end

  module FactoryMethods
    extend ActiveSupport::Concern

    module ClassMethods
      def create_split(params)
        copy = nil

        Dmail.transaction do
          # recipient's copy
          copy = Dmail.new(params)
          copy.owner_id = copy.to_id
          copy.save unless copy.to_id == copy.from_id

          # sender's copy
          copy = Dmail.new(params)
          copy.owner_id = copy.from_id
          copy.is_read = true
          copy.save
        end

        copy
      end

      def create_automated(params)
        dmail = Dmail.new(from: User.system, **params)
        dmail.owner = dmail.to
        dmail.save!
        dmail
      end
    end

    def build_response(options = {})
      Dmail.new do |dmail|
        if title.start_with?("Re: ")
          dmail.title = title
        else
          dmail.title = "Re: #{title}".truncate(200)
        end
        dmail.owner_id = from_id
        dmail.body = quoted_body
        if owner_id == from_id
          dmail.to_id = to_id unless options[:forward]
          dmail.from_id = from_id
        else
          dmail.to_id = from_id unless options[:forward]
          dmail.from_id = to_id
        end
      end
    end
  end

  module SearchMethods
    def folder_matches(folder)
      case folder
      when "received"
        active.received
      when "unread"
        active.received.unread
      when "sent"
        active.sent
      when "deleted"
        deleted
      else
        all
      end
    end

    def search(params, current_user)
      q = search_attributes(params, current_user: current_user)
      parsed = parse_search_params!(params, message_matches: :string, folder: :string)
      q = q.where_text_matches([:title, :body], parsed[:message_matches])

      q = q.folder_matches(parsed[:folder])

      q.apply_default_order(params)
    end
  end

  concerning :AuthorizationMethods do
    class_methods do
      # XXX hack so that rails' signed_id mechanism works with our pre-existing dmail keys.
      # https://github.com/rails/rails/blob/main/activerecord/lib/active_record/signed_id.rb
      def signed_id_verifier_secret
        key_generator = ActiveSupport::KeyGenerator.new(Rails.application.secret_key_base, iterations: 1000, hash_digest_class: OpenSSL::Digest::SHA1)
        key_generator.generate_key("dmail_link", 64)
      end

      def combine_signed_id_purposes(purpose)
        purpose
      end
    end

    def key
      signed_id(purpose: "dmail_link") if persisted?
    end
  end

  include AddressMethods
  include FactoryMethods
  extend SearchMethods

  # @rbs owner: User -- The user whose dmails to mark as read.
  # @rbs return: Dmail::ActiveRecord_Relation -- The owner's dmails.
  def self.mark_all_as_read(owner)
    owner.with_lock do
      owner.dmails.unread.update_all(is_read: true, updated_at: Time.zone.now)
      owner.update!(unread_dmail_count: owner.dmails.active.unread.count)
    end

    owner.dmails
  end

  def quoted_body
    "[quote]\n#{from.pretty_name} said:\n\n#{body}\n[/quote]\n\n"
  end

  def send_email
    if is_recipient? && !is_deleted? && to.receive_email_notifications? && !disable_email_notifications
      UserMailer.with(headers: { "X-Danbooru-Dmail": Routes.dmail_url(self) }).dmail_notice(self).deliver_later
    end
  end

  def is_automated?
    from == User.system
  end

  def is_recipient?
    owner == to
  end

  def update_unread_dmail_count
    return unless saved_change_to_id? || saved_change_to_is_read? || saved_change_to_is_deleted? || destroyed?

    owner.with_lock do
      unread_count = owner.dmails.active.unread.count
      owner.update!(unread_dmail_count: unread_count)
    end
  end

  def dtext_shortlink(key: false, **_options)
    key ? "dmail ##{id}/#{self.key}" : "dmail ##{id}"
  end

  def self.available_includes
    [:owner, :to, :from]
  end
end
