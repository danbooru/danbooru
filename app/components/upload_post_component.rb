# frozen_string_literal: true

class UploadPostComponent < ApplicationComponent
  extend Memoist

  DEFAULT_EDIT_CONTAINER_WIDTH = 480
  MIN_EDIT_CONTAINER_WIDTH = 180

  delegate :edit_form_for, :embed_wiki, :exclamation_icon, :help_tooltip, :link_to_media_asset, :link_to_wiki, :render_source_data, to: :helpers

  attr_reader :upload_media_asset, :post, :current_user, :dock_position, :edit_container_width, :upload, :media_asset, :source, :source_site

  # @rbs upload_media_asset: UploadMediaAsset
  # @rbs post: Post
  # @rbs current_user: User
  # @rbs upload_edit_panel_dock: String?
  # @rbs upload_edit_container_width: String?
  def initialize(upload_media_asset:, post:, current_user:, upload_edit_panel_dock: nil, upload_edit_container_width: nil)
    @upload_media_asset = upload_media_asset
    @post = post
    @current_user = current_user
    @dock_position = Danbooru::JSON.parse(upload_edit_panel_dock)
    @dock_position = "auto" if !dock_position.in?(%w[auto left right bottom])
    @edit_container_width = Integer(upload_edit_container_width, exception: false)&.clamp(MIN_EDIT_CONTAINER_WIDTH..) || DEFAULT_EDIT_CONTAINER_WIDTH

    @upload = upload_media_asset.upload
    @media_asset = upload_media_asset.media_asset
    @source = upload_media_asset.source_extractor
    @source_site = upload_media_asset.parsed_canonical_url&.source_site

    super
  end

  # True if the upload rules should be shown to the user.
  def show_upload_rules? #: bool
    current_user.post_upload_count < 10
  end

  # True if the upload rules have been updated since the user's last post.
  def help_updated? #: bool
    WikiPage.find_by_title("help:upload_notice")&.updated_at.to_i > current_user.posts.maximum(:created_at).to_i
  end

  # The name of the site, normalized to tag form.
  memoize def site_name #: String?
    source_site&.name&.downcase&.tr(" ", "_")
  end

  # The name of the `bad_<site>_link` wiki, or `bad_link` if it doesn't exist.
  memoize def bad_link_wiki_name #: String
    if site_name.present? && WikiPage.undeleted.exists?(title: "bad_#{site_name}_link")
      "bad_#{site_name}_link"
    else
      "bad_link"
    end
  end

  # The name of the `<site>_sample` wiki, or `image_sample` if it doesn't exist.
  memoize def image_sample_wiki_name #: String
    if site_name.present? && WikiPage.undeleted.exists?(title: "#{site_name}_sample")
      "#{site_name}_sample"
    else
      "image_sample"
    end
  end

  # The list of pixel-perfect duplicates.
  memoize def duplicates #: Post::ActiveRecord_Relation
    Post.joins(:media_asset).where("media_assets.pixel_hash": media_asset.pixel_hash).load
  end
end
