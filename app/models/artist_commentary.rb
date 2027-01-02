# frozen_string_literal: true

class ArtistCommentary < ApplicationRecord
  # this is the order in which the commentary form displays the tags
  COMMENTARY_TAGS = [
    "commentary",
    "check_commentary",
    "partial_commentary",
    "commentary_request",
    "untranslatable_commentary",
  ]

  attribute :id, :id
  attribute :post_id, :id

  # The tag to set on the post when the commentary is saved, "none" to remove it, or nil to leave it alone.
  attr_accessor :commentary_tag

  dtext_attribute :original_title, disable_mentions: true, inline: true
  dtext_attribute :translated_title, disable_mentions: true, inline: true
  dtext_attribute :original_description, disable_mentions: true
  dtext_attribute :translated_description, disable_mentions: true

  validates :post_id, uniqueness: true
  validates :original_title, length: { maximum: 600 }, if: :original_title_changed?
  validates :translated_title, length: { maximum: 300 }, if: :translated_title_changed?
  validates :original_description, length: { maximum: 55_000 }, if: :original_description_changed?
  validates :translated_description, length: { maximum: 55_000 }, if: :translated_description_changed?
  validates :commentary_tag, inclusion: { in: [*COMMENTARY_TAGS, "none"], message: "must be #{COMMENTARY_TAGS.join(", ")}, or none" }, allow_nil: true
  belongs_to :post
  has_many :versions, -> { order("artist_commentary_versions.id ASC") }, class_name: "ArtistCommentaryVersion", dependent: :destroy, foreign_key: :post_id, primary_key: :post_id
  has_one :previous_version, -> { order(id: :desc) }, class_name: "ArtistCommentaryVersion", foreign_key: :post_id, primary_key: :post_id
  before_save :lock_post, if: :commentary_tag
  after_save :create_version
  after_save :tag_post

  scope :original_absent, -> { where(original_title: "").where(original_description: "") }
  scope :original_present, -> { where.not(original_title: "").or(where.not(original_description: "")) }
  scope :translation_absent, -> { where(translated_title: "").where(translated_description: "") }
  scope :translation_present, -> { where.not(translated_title: "").or(where.not(translated_description: "")) }
  scope :translated, -> { original_present.translation_present }
  scope :untranslated, -> { original_present.translation_absent }
  scope :deleted, -> { original_absent.translation_absent }
  scope :undeleted, -> { original_present.or(translation_present) }

  module SearchMethods
    def text_matches(query)
      where_text_matches(%i[original_title original_description translated_title translated_description], query)
    end

    def search(params, current_user)
      q = search_attributes(params, current_user: current_user)

      parsed = parse_search_params!(params, text_matches: :string, original_present: :boolean, translated_present: :boolean, is_deleted: :boolean)

      if parsed[:text_matches]
        q = q.text_matches(parsed[:text_matches])
      end

      if parsed[:original_present] == true
        q = q.where("(original_title != '') or (original_description != '')")
      elsif parsed[:original_present] == false
        q = q.where("(original_title = '') and (original_description = '')")
      end

      if parsed[:translated_present] == true
        q = q.where("(translated_title != '') or (translated_description != '')")
      elsif parsed[:translated_present] == false
        q = q.where("(translated_title = '') and (translated_description = '')")
      end

      if parsed[:is_deleted] == true
        q = q.deleted
      elsif parsed[:is_deleted] == false
        q = q.undeleted
      end

      case params[:order]
      when "id_asc"
        q = q.order(id: :asc)
      when "post_id", "post_id_desc"
        q = q.order(post_id: :desc)
      when "post_id_asc"
        q = q.order(post_id: :asc)
      when "updated_at", "updated_at_desc"
        q = q.order(updated_at: :desc, id: :desc)
      when "updated_at_asc"
        q = q.order(updated_at: :asc, id: :asc)
      else
        q = q.apply_default_order(params)
      end

      q
    end
  end

  def original_present?
    original_title.present? || original_description.present?
  end

  def translated_present?
    translated_title.present? || translated_description.present?
  end

  def any_field_present?
    original_present? || translated_present?
  end

  module VersionMethods
    def create_version
      return unless saved_changes?

      if merge_version?
        merge_version
      else
        create_new_version
      end
    end

    def merge_version?
      previous_version && previous_version.updater == CurrentUser.user && previous_version.updated_at > 1.hour.ago
    end

    def merge_version
      previous_version.update(
        original_title: original_title,
        original_description: original_description,
        translated_title: translated_title,
        translated_description: translated_description,
      )
    end

    def create_new_version
      versions.create(
        original_title: original_title,
        original_description: original_description,
        translated_title: translated_title,
        translated_description: translated_description,
      )
    end

    # Revert to a previous version.
    #
    # @rbs version: ArtistCommentaryVersion -- The version to revert to.
    # @rbs attributes: Array[Symbol] -- The attributes the user is allowed to change. The others are left as they are.
    # @rbs return: bool -- False if the old version is no longer valid.
    def revert_to(version, attributes:)
      update({
        original_title: version.original_title,
        original_description: version.original_description,
        translated_title: version.translated_title,
        translated_description: version.translated_description,
      }.slice(*attributes))
    end
  end

  extend SearchMethods
  include VersionMethods

  def current_commentary_tag #: String
    # Check `untranslatable_commentary` before `commentary`, because it implies it.
    ["untranslatable_commentary", *COMMENTARY_TAGS].find { |tag| post.has_tag?(tag) } || "none"
  end

  # Lock the post before the commentary is written, in the same order as `Post#expunge!`, to prevent deadlocks.
  def lock_post
    post.lock!
  end

  def tag_post
    return if commentary_tag.nil?

    # Skip saving the post if its commentary tags won't change.
    current_tags = COMMENTARY_TAGS & post.tag_array
    current_tags -= ["commentary"] if commentary_tag == "untranslatable_commentary" # `untranslatable_commentary` implies `commentary`
    return if current_tags == [commentary_tag].without("none")

    preselected = commentary_tag == current_commentary_tag
    post.remove_tag(*COMMENTARY_TAGS)
    post.add_tag(commentary_tag) unless commentary_tag == "none"

    # Keep the commentary if the user left the form's preselected tag alone, even if the post can't be saved.
    return if post.save || preselected

    errors.add(:base, post.errors.full_messages.join("; "))
    raise ActiveRecord::Rollback
  end

  def self.available_includes
    [:post]
  end
end
