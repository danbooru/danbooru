# frozen_string_literal: true

class PostReplacement < ApplicationRecord
  belongs_to :post
  belongs_to :creator, class_name: "User"
  belongs_to :media_asset, optional: true
  belongs_to :old_media_asset, optional: true, class_name: "MediaAsset"

  before_validation :initialize_fields, on: :create
  before_create :process!

  attr_accessor :replacement_file, :final_source, :tags

  attribute :id, :id
  attribute :replacement_url, default: ""

  validates :replacement_file, uploaded_filename: true, on: :create
  validates :replacement_url, length: { maximum: 2000 }, if: :replacement_url_changed?

  def initialize_fields
    self.original_url = post.source
    self.old_file_ext = post.file_ext
    self.old_file_size = post.file_size
    self.old_image_width = post.image_width
    self.old_image_height = post.image_height
    self.old_md5 = post.md5
    self.old_media_asset = post.media_asset
  end

  concerning :Search do
    class_methods do
      def search(params, current_user)
        q = search_attributes(params, current_user: current_user)
        q.apply_default_order(params)
      end
    end
  end

  def process!
    PostReplacementProcessor.new(post: post, replacement: self).process!
  end

  def suggested_tags_for_removal
    tags = post.tag_array.select do |tag|
      Danbooru.config.post_replacement_tag_removals.any? do |pattern|
        tag.match?(/\A#{pattern}\z/i)
      end
    end

    tags = tags.map { |tag| "-#{tag}" }
    tags.join(" ")
  end

  def self.available_includes
    [:creator, :post, :media_asset, :old_media_asset]
  end
end
