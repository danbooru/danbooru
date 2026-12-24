require "test_helper"

class FFmpegTest < ActiveSupport::TestCase
  # Encode a 0.3 second video showing the same image twice, and yield it.
  def encode(format:, **options)
    images = Array.new(2) { MediaFile.open(File.expand_path("test/files/apng/not_apng.png")) }

    Danbooru::Tempfile.create(["ffmpeg-test-", ".#{format}"]) do |output|
      FFmpeg.encode_images!(images, [100, 200], output.path, format:, **options)
      yield MediaFile.open(output.path)
    end
  end

  def encode_error(**options)
    assert_raises(RuntimeError, NotImplementedError) { encode(**options) { flunk } }.message
  end

  context "FFmpeg" do
    should "accept a path" do
      video = FFmpeg.new("test/files/webm/test-512x512.webm")

      assert_equal(512, video.width)
      assert_equal(512, video.height)
    end

    context ".encode_images!" do
      setup do
        skip unless MediaFile.videos_enabled?
      end

      should "encode mp4s" do
        encode(format: :mp4, codec: :avc, pix_fmt: :yuv420p) do |video|
          assert_equal([:mp4, "h264", [16, 16], 2, 0.3], [video.file_ext, video.video_codec, video.dimensions, video.frame_count, video.duration.round(2)])
        end

        encode(format: :mp4, codec: :hevc, pix_fmt: :yuv420p, width: 64, height: 64) do |video|
          assert_equal([:mp4, "hevc", [64, 64], 2, 0.3], [video.file_ext, video.video_codec, video.dimensions, video.frame_count, video.duration.round(2)])
        end
      end

      should "encode mkvs" do
        encode(format: :mkv, codec: :h264, pix_fmt: :yuv420p) do |video|
          assert_equal(["matroska", "h264", [16, 16], 2, 0.3], [video.exif_metadata["Matroska:DocType"], video.video_codec, video.dimensions, video.frame_count, video.duration.round(2)])
        end
      end

      should "encode lossless videos" do
        encode(format: :mp4, quality: :lossless, pix_fmt: :yuv444p) do |video|
          assert_equal(["h264", "High 4:4:4 Predictive"], [video.video_codec, video.video_stream[:profile]])
        end

        encode(format: :mp4, codec: :h265, quality: :lossless, pix_fmt: :yuv420p) do |video|
          assert_equal(["hevc", 2], [video.video_codec, video.frame_count])
        end

        encode(format: :webm, quality: :lossless, pix_fmt: :yuv420p) do |video|
          assert_equal(["vp9", 2], [video.video_codec, video.frame_count])
        end
      end

      should "reject formats and codecs that can't be used together" do
        assert_equal("vp8 is not supported by mp4", encode_error(format: :mp4, codec: :vp8))
        assert_equal("h264 is not supported by webm", encode_error(format: :webm, codec: :h264))
        assert_equal("unsupported format: avi", encode_error(format: :avi))
        assert_equal("unsupported codec: theora", encode_error(format: :mkv, codec: :theora))
        assert_equal("lossless encoding is not supported for VP8", encode_error(format: :webm, codec: :vp8, quality: :lossless))
        assert_equal("lossless encoding is not supported for libsvt AV1", encode_error(format: :webm, codec: :av1, quality: :lossless))
        assert_equal("two-pass encoding is not supported for h264", encode_error(format: :mp4, two_pass: true))
      end
    end
  end
end
