# frozen_string_literal: true

# This component renders a post's image or video the way the post's page shows it, including the user's image size,
# the blacklist's data attributes, and the notice shown instead of the image when the user can't see the post.
# Anything in the block is drawn on top of the image, like notes.
class PostMediaComponent < ApplicationComponent
  attr_reader :post, :current_user, :size, :start_time, :html_options, :media_html_options

  # @rbs post: Post -- The post to show.
  # @rbs current_user: User -- The user viewing the post.
  # @rbs size: String -- "original" to show the original file, or "large" to show the sample.
  # @rbs start_time: Float -- The time (in seconds) at which a video should start playing.
  # @rbs html: Hash[untyped, untyped] -- HTML options for the <section class="image-container"> element.
  # @rbs media_html: Hash[untyped, untyped] -- HTML options for the <img> or video element.
  def initialize(post:, current_user:, size: current_user.default_image_size, start_time: 0, html: {}, media_html: {})
    super
    @post = post
    @current_user = current_user
    @size = size
    @start_time = start_time
    @html_options = html
    @media_html_options = media_html
  end

  def data_attributes #: Hash[String, untyped]
    attributes = {
      "data-id" => post.id,
      "data-tags" => post.tag_string,
      "data-rating" => post.rating,
      "data-large-width" => post.large_image_width,
      "data-large-height" => post.large_image_height,
      "data-width" => post.image_width,
      "data-height" => post.image_height,
      "data-flags" => post.status_flags,
      "data-score" => post.score,
      "data-uploader-id" => post.uploader_id,
      "data-source" => post.source,
      "data-normalized-source" => post.normalized_source,
      "data-can-have-notes" => post.can_have_notes?,
    }

    if post.visible?(current_user)
      attributes["data-file-url"] = post.file_url
    end

    attributes
  end
end
