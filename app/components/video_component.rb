# frozen_string_literal: true

# This component is used to render a video or ugoira. It provides controls for playing the video and for switching between
# the media asset's variants.
class VideoComponent < ApplicationComponent
  delegate :play_icon, :pause_icon, :expand_icon, :minimize_icon, :gear_icon, :check_icon,
           :volume_high_icon, :volume_medium_icon, :volume_low_icon, :no_sound_icon, to: :helpers

  attr_reader :media_asset, :current_user, :default_quality, :variants, :autoplay, :muted, :start_time, :tagged_filenames, :html_options

  # @rbs media_asset: MediaAsset -- The media asset to be displayed.
  # @rbs current_user: User -- The user viewing the video.
  # @rbs default_quality: Symbol -- `:original` to display the original file by default, or `:sample` to display the
  #   sample.
  # @rbs autoplay: bool -- Whether the video should play by default.
  # @rbs muted: bool -- Whether the video should be muted by default.
  # @rbs start_time: Float -- The time (in seconds) at which the video should start playing. By default, the video will
  #   start from the beginning.
  # @rbs tagged_filenames: bool -- Whether to include the post's tags in the video filenames.
  # @rbs html: Hash[untyped, untyped] -- HTML options for the <div class="video-component"> element.
  def initialize(media_asset, current_user:, default_quality: :original, autoplay: true, muted: false, start_time: 0, tagged_filenames: false, html: {}) # rubocop:disable Metrics/ParameterLists
    super
    @media_asset = media_asset
    @current_user = current_user
    @variants = [:sample, :full, :original].select { |q| media_asset.has_variant?(q) }
    @default_quality = default_quality.to_sym
    @default_quality = :original unless @variants.include?(@default_quality)
    @autoplay = autoplay
    @muted = muted
    @start_time = start_time.finite? ? start_time : 0
    @tagged_filenames = tagged_filenames
    @html_options = html
  end

  # @rbs return: String -- The URL of the variant, with the post's tags in the filename if `tagged_filenames` is true.
  def file_url(variant)
    slug = media_asset.post&.seo_tags if tagged_filenames
    variant.file_url(slug.to_s, user: current_user)
  end

  def frame_delays
    media_asset.media_metadata.metadata["Ugoira:FrameDelays"]
  end

  def frame_offsets
    media_asset.media_metadata.metadata["Ugoira:FrameOffsets"]
  end

  def variant_name(variant)
    if variant == :sample && media_asset.is_ugoira?
      "WebM"
    else
      variant.to_s.titleize
    end
  end
end
