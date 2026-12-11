# frozen_string_literal: true

# A MediaFile for a webm or mp4 video. Uses ffmpeg to generate preview
# thumbnails.
#
# @see https://github.com/streamio/streamio-ffmpeg
class MediaFile::Video < MediaFile
  delegate :duration, :playback_duration, :frame_durations, :frame_count, :frame_rate, :has_audio?, :is_corrupt?,
           :major_brand, :pix_fmt, :video_codec, :video_bit_rate, :video_stream, :video_streams, :audio_codec, :audio_bit_rate,
           :audio_stream, :audio_streams, :silence_duration, :silence_percentage, :average_loudness, :peak_loudness,
           :loudness_range, :error, :packet_count, to: :video

  def close
    super
    @preview_frame&.close
  end

  # @return [Array<(Integer, Integer)>] The width and height of the video, as it is displayed.
  def dimensions
    video.display_dimensions || [0, 0]
  end

  # @return [Array<(Integer, Integer)>] The raw width and height of the video, before aspect ratio scaling.
  def raw_dimensions
    video.raw_dimensions || [0, 0]
  end

  def metadata
    super.merge({
      "FFmpeg:Error" => error,
      "FFmpeg:MajorBrand" => major_brand,
      "FFmpeg:PixFmt" => pix_fmt,
      "FFmpeg:FrameCount" => frame_count,
      "FFmpeg:VideoCodec" => video_codec,
      "FFmpeg:VideoProfile" => video_stream[:profile],
      "FFmpeg:VideoBitRate" => video_bit_rate,
      "FFmpeg:AudioCodec" => audio_codec,
      "FFmpeg:AudioProfile" => audio_stream[:profile],
      "FFmpeg:AudioLayout" => audio_stream[:channel_layout],
      "FFmpeg:AudioBitRate" => audio_bit_rate,
      "FFmpeg:AudioPeakLoudness" => peak_loudness,
      "FFmpeg:AudioAverageLoudness" => average_loudness,
      "FFmpeg:AudioLoudnessRange" => loudness_range,
      "FFmpeg:AudioSilencePercentage" => silence_percentage,
    }.compact_blank)
  end

  def is_supported?
    return false if video_streams.size != 1
    # Reject videos whose container claims a different raw size than the decoded frames. If no frames could be decoded, the video is corrupt instead.
    return false if video.raw_dimensions.present? && video.raw_dimensions != container_raw_dimensions
    # MP4s also store a display size in pixels (tkhd / ImageWidth); reject if it doesn't match the decoded display size. WebMs can use non-pixel DisplayUnits, so skip them.
    # Allow 1 pixel of difference in width, because the decoded display width is rounded but the tkhd width may be truncated (18.96 => 19 vs 18).
    return false if is_mp4? && video.display_dimensions.present? && ((video.display_dimensions[0] - exif_metadata.width.to_i).abs > 1 || video.display_dimensions[1] != exif_metadata.height)
    # Reject videos with extreme pixel aspect ratios (stretched or squished more than 4x), which otherwise pass the container and size checks.
    return false if video.sample_aspect_ratios.any? { |sar| !sar.in?(Rational(1, 4)..Rational(4, 1)) }
    return false if audio_streams.size > 1
    return false if is_webm? && exif_metadata["Matroska:DocType"] != "webm"
    return false if is_webm? && !video_codec.in?(%w[vp8 vp9 av1])
    return false if is_mp4? && !video_codec.in?(%w[h264 hevc vp9 av1])
    return false if has_audio? && is_webm? && !audio_codec.in?(%w[opus vorbis])
    return false if has_audio? && is_mp4? && !audio_codec.in?(%w[aac mp3 opus])

    # Only allow pixel formats supported by most browsers. Don't allow 10-bit video or 4:4:4 subsampling (neither are supported by Firefox).
    #
    # yuv420p:  8-bit YUV, 4:2:0 subsampling. The vast majority of videos use this format.
    # yuvj420p: 8-bit YUV, 4:2:0 subsampling, color range restricted to 16-235. Uncommon, but widely supported.
    # yuv444p:  8-bit YUV, 4:4:4 subsampling (i.e. no subsampling). Uncommon, not supported by Firefox.
    # yuv420p10le: 10-bit YUV, 4:2:0 subsampling (i.e. 10-bit video). Uncommon, not supported by Firefox.
    # gbrp: 8-bit RGB (used by VP9). Uncommon, but widely supported.
    #
    # https://github.com/FFmpeg/FFmpeg/blob/master/libavutil/pixfmt.h
    return false if pix_fmt.present? && !pix_fmt.in?(%w[yuv420p yuvj420p gbrp])

    true
  end

  private

  def video
    FFmpeg.new(self)
  end

  # The raw width and height stored in the container metadata. MP4s store the raw size in Track1:SourceImageWidth
  # (and the displayed size in Track1:ImageWidth). WebMs store the raw size in Track1:ImageWidth (and the displayed
  # size in Track1:DisplayWidth, which may be in non-pixel units).
  #
  # @return [Array<(Integer, Integer)>]
  def container_raw_dimensions
    if is_mp4?
      width = exif_metadata.find { |name, _value| name.match?(/\ATrack\d+:SourceImageWidth\z/) }&.second || exif_metadata.width
      height = exif_metadata.find { |name, _value| name.match?(/\ATrack\d+:SourceImageHeight\z/) }&.second || exif_metadata.height
      [width, height]
    else
      [exif_metadata.width, exif_metadata.height]
    end
  end

  def preview_frame
    @preview_frame ||= video.smart_video_preview!
  end

  memoize :video, :dimensions, :raw_dimensions, :metadata, :duration, :has_audio?
end
