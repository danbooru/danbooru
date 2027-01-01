# frozen_string_literal: true

class DtextLink < ApplicationRecord
  # The max length of a link in bytes. Postgres can't index values longer than 2712 bytes (1/3 of an 8kb page).
  MAX_LINK_LENGTH = 2048

  attribute :id, :id, limit: 8

  belongs_to :model, polymorphic: true
  belongs_to :linked_wiki, primary_key: :title, foreign_key: :link_target, class_name: "WikiPage", optional: true
  belongs_to :linked_tag, primary_key: :name, foreign_key: :link_target, class_name: "Tag", optional: true
  belongs_to :embedded_post, foreign_key: :link_target, class_name: "Post", optional: true
  belongs_to :embedded_media_asset, foreign_key: :link_target, class_name: "MediaAsset", optional: true

  enum :link_type, {
    wiki_link: 0,
    external_link: 1,
    embedded_post: 2,
    embedded_media_asset: 3,
    forum_topic_link: 10,
    forum_post_link: 11,
  }

  before_validation :normalize_link_target
  # validates :link_target, uniqueness: { scope: [:model_type, :model_id] }

  scope :wiki_page, -> { where(model_type: "WikiPage") }
  scope :forum_post, -> { where(model_type: "ForumPost") }
  scope :pool, -> { where(model_type: "Pool") }
  scope :embedded_media, -> { where(link_type: %i[embedded_post embedded_media_asset]) }

  def self.model_types
    %w[WikiPage ForumPost Pool]
  end

  # @rbs dtext: DText
  def self.new_from_dtext(dtext)
    dtext.links.map { |type, target| DtextLink.new(link_type: type, link_target: target) }
  end

  def self.search(params, current_user)
    q = search_attributes(params, current_user: current_user)
    q.apply_default_order(params)
  end

  def normalize_link_target
    if wiki_link?
      self.link_target = WikiPage.normalize_title(link_target)
    end

    # Links can still be too long in old text, or in text that is saved without validations.
    self.link_target = link_target.truncate_bytes(MAX_LINK_LENGTH, omission: "")
  end

  def self.attribute_restriction(*)
    where(link_type: :wiki_link)
  end

  def self.available_includes
    [:model, :linked_wiki, :linked_tag, :embedded_post, :embedded_media_asset]
  end
end
