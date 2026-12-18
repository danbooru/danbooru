# frozen_string_literal: true

class PostPreviewComponent < ApplicationComponent
  # The default size of standalone thumbnails not in a gallery. See also
  # PostGalleryComponent::DEFAULT_SIZE for the default size of thumbnails in a gallery.
  DEFAULT_SIZE = "180"

  SIZES = %w[150 180 225 225w 270 270w 360 540 720]

  with_collection_parameter :post
  renders_one :footer

  attr_reader :post, :tags, :size, :classes, :html, :show_deleted, :link_target, :show_votes, :fit, :save_data, :current_user, :options

  delegate :external_link_to, :time_ago_in_words_tagged, :duration_to_hhmmss, :render_post_votes, :sound_icon, to: :helpers
  delegate :image_width, :image_height, :file_ext, :file_size, :duration, :is_animated?, to: :media_asset
  delegate :media_asset, to: :post

  # @rbs post: Post -- The post to show the thumbnail for.
  # @rbs tags: String -- The current tag search, if any. Left out of the thumbnail link if it's over 1000 characters.
  # @rbs size: String -- The size of the thumbnail. One of "150", "180", "225",
  #   "225w", "270", "270w", or "360".
  # @rbs classes: String? -- A list of CSS classes to apply to the container.
  # @rbs html: Hash[untyped, untyped] -- A list of HTML attributes to apply to the container.
  # @rbs show_deleted: bool -- If true, show thumbnails for deleted posts.
  #   If false, hide thumbnails of deleted posts.
  # @rbs show_votes: bool -- If true, show scores and vote buttons beneath the thumbnail.
  # @rbs save_data: bool -- If true, save data by not serving higher quality thumbnails
  #   on 2x pixel density displays. Default: false.
  # @rbs link_target: ApplicationRecord -- What the thumbnail links to (default: the post).
  # @rbs current_user: User -- The current user.
  # @rbs fit: Symbol -- If `:fixed`, make the thumbnail container a fixed size
  #   (e.g. 180x180), even if the thumbnail image is smaller than that. If `:compact`,
  #   make the thumbnail container shrink to the same size as the thumbnail image.
  def initialize(post:, tags: "", size: DEFAULT_SIZE, classes: nil, html: {}, show_deleted: false, show_votes: false, link_target: post, save_data: CurrentUser.save_data, fit: :compact, current_user: CurrentUser.user, **options)
    super
    @post = post
    @tags = tags.presence if tags.to_s.length <= 1000 # Long searches would be repeated in every thumbnail on the page.
    @size = size.presence || DEFAULT_SIZE
    @classes = classes
    @html = html
    @show_deleted = show_deleted
    @show_votes = show_votes
    @link_target = link_target
    @fit = fit
    @save_data = save_data
    @current_user = current_user
    @options = options
  end

  def render?
    post.present? && post.visible?(current_user) && (!post.is_deleted? || show_deleted)
  end

  def article_attrs
    { class: [classes, *preview_class].compact.join(" "), **data_attributes, **html }
  end

  # The path the thumbnail links to, including the current search.
  def link_path #: String
    return polymorphic_path(link_target, q: tags) unless link_target.is_a?(Post)

    # Add the search by hand, because Rails generates paths much faster when they don't have any params.
    tags ? "#{post_path(link_target)}?#{{ q: tags }.to_query}" : post_path(link_target)
  end

  def variant
    case size
    when "150", "180"
      media_asset.variant("180x180")
    when "225", "225w"
      media_asset.variant("360x360")
    when "270", "270w"
      media_asset.variant("360x360")
    when "360"
      media_asset.variant("360x360")
    when "540", "720"
      media_asset.variant("720x720")
    else
      media_asset.variant("180x180")
    end
  end

  def tooltip
    "#{post.tag_string} rating:#{post.rating} score:#{post.score}"
  end

  def preview_class
    klass = ["post-preview"]
    klass << "post-status-pending" if post.is_pending?
    klass << "post-status-flagged" if post.is_flagged?
    klass << "post-status-deleted" if post.is_deleted?
    klass << "post-status-has-parent" if post.parent_id
    klass << "post-status-has-children" if post.has_visible_children?
    klass << "post-preview-show-votes" if show_votes
    klass << "post-preview-fit-#{fit}"
    klass << "post-preview-#{size}"
    klass
  end

  def data_attributes
    {
      "data-id" => post.id,
      "data-tags" => post.tag_string,
      "data-rating" => post.rating,
      "data-flags" => post.status_flags,
      "data-score" => post.score,
      "data-uploader-id" => post.uploader_id,
    }
  end

  def has_sound?
    is_animated? && post.has_tag?("sound")
  end
end
