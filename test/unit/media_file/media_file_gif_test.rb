require "test_helper"

class MediaFileGifTest < ActiveSupport::TestCase
  context "Pixel hashes" do
    should "stay the same" do
      should_have_pixel_hashes(
        "gif",
        "test/files/gif/corrupt-static.gif" => "edf5df0fbbafb63c1690ed2ac415d148",
        "test/files/gif/test-1x16500.gif" => "b0eba4d4a1653f4e7ae16a8160b24190",
        "test/files/gif/test-6000x4000.gif" => "9b5c168fd91cb44effa9613d62883748",
        "test/files/gif/test-animated-1.2s.gif" => "b1a5600b05e5c3ba928d3d0c449cdb51",
        "test/files/gif/test-animated-3.35s.gif" => "19edaa531608a8cb88ba6218ba0be056",
        "test/files/gif/test-animated-400x281.gif" => "86111e25a4d51e7eb5b7ac6ed29cf22c",
        "test/files/gif/test-animated-86x52-loop-1.gif" => "ef253e042e4361c42e0364c9cc604884",
        "test/files/gif/test-animated-86x52-loop-2.gif" => "8bdff44c32f8150c1f315172f09ed0da",
        "test/files/gif/test-animated-86x52.gif" => "77d89bda37ea3af09158ed3282f8334f",
        "test/files/gif/test-corrupt.gif" => "10c6d2a8934a6efacb8b864a512e0f74",
        "test/files/gif/test-frame-outside-screen.gif" => "7c7071662c181e3f85f1c7372e128705",
        "test/files/gif/test-static-32x32-interlaced.gif" => "d42cd8553aa008b4ef9bc253ff4f1239",
        "test/files/gif/test-static-32x32.gif" => "d42cd8553aa008b4ef9bc253ff4f1239",
        "test/files/gif/test.gif" => "446ddbb45f40265e565efbc8229d5eea",
      )
    end
  end

  context "Previews" do
    should "be generated properly" do
      should_generate_previews(
        "gif",
        "test/files/gif/corrupt-static.gif" => [108, 150, "b682795b5f58612cd858e088d2c47dd3"],
        # XXX: no preview because the width rounds down to 0. See the #7118 test below.
        "test/files/gif/test-1x16500.gif" => :known_bug,
        "test/files/gif/test-6000x4000.gif" => [150, 100, "3f2de228a99bd5652dcedfa32a1bb09c"],
        "test/files/gif/test-animated-1.2s.gif" => [126, 150, "a3a118c6d37c86a442fde0183fd5d8f4"],
        "test/files/gif/test-animated-3.35s.gif" => [150, 111, "107f827758d037184e4b73ace7045c8a"],
        "test/files/gif/test-animated-400x281.gif" => [150, 105, "1a86c43f6e840a8b63431c8afc941d65"],
        "test/files/gif/test-animated-86x52-loop-1.gif" => [86, 52, "75ca4bd11e1e40b9ce1cc19c1486d371"],
        "test/files/gif/test-animated-86x52-loop-2.gif" => [86, 52, "75ca4bd11e1e40b9ce1cc19c1486d371"],
        "test/files/gif/test-animated-86x52.gif" => [86, 52, "75ca4bd11e1e40b9ce1cc19c1486d371"],
        "test/files/gif/test-corrupt.gif" => [119, 150, "99cc466982582c6b827deb5a84e04cc4"],
        "test/files/gif/test-frame-outside-screen.gif" => [64, 48, "3e23c646452019cf77a3d6cda4159986"],
        "test/files/gif/test-static-32x32-interlaced.gif" => [32, 32, "0350b62780a6fcad56455248de1f9eba"],
        "test/files/gif/test-static-32x32.gif" => [32, 32, "0350b62780a6fcad56455248de1f9eba"],
        "test/files/gif/test.gif" => [150, 150, "be48f1fc16c4d41bd10193f4f2a11f90"],
      )
    end

    should "be generated properly as WebP" do
      should_generate_previews(
        "gif",
        format: :webp,
        "test/files/gif/corrupt-static.gif" => [518, 720, "671e7e16de6474fbc5a6e6e0f10900ac"],
        # XXX: no preview because the width rounds down to 0. See the #7118 test below.
        "test/files/gif/test-1x16500.gif" => :known_bug,
        "test/files/gif/test-6000x4000.gif" => [720, 480, "60f8a85a778f16a05c5f5516cccf7a84"],
        "test/files/gif/test-animated-1.2s.gif" => [241, 286, "c5547fceef5cb20057a5c72d0d1855fa"],
        "test/files/gif/test-animated-3.35s.gif" => [241, 178, "afca0c3a92295845b10052a85303eab9"],
        "test/files/gif/test-animated-400x281.gif" => [400, 281, "0b60062439dd6b3d328a1909e701efca"],
        "test/files/gif/test-animated-86x52-loop-1.gif" => [86, 52, "2ce37561b7a706e59ff7fab30f4ef9f9"],
        "test/files/gif/test-animated-86x52-loop-2.gif" => [86, 52, "2ce37561b7a706e59ff7fab30f4ef9f9"],
        "test/files/gif/test-animated-86x52.gif" => [86, 52, "2ce37561b7a706e59ff7fab30f4ef9f9"],
        "test/files/gif/test-corrupt.gif" => [475, 600, "d437f1407a20be7930c92090b46b3381"],
        "test/files/gif/test-frame-outside-screen.gif" => [64, 48, "0b9ca7b2e1511afde346085e61362e14"],
        "test/files/gif/test-static-32x32-interlaced.gif" => [32, 32, "b635289ffefdf4a39e878aeaa6df453d"],
        "test/files/gif/test-static-32x32.gif" => [32, 32, "b635289ffefdf4a39e878aeaa6df453d"],
        "test/files/gif/test.gif" => [400, 400, "b7599b442e2b7a98bd8bfe79c074e306"],
      )
    end
  end

  context "a normal animated GIF" do
    should "be parsed correctly" do
      file = MediaFile.open("test/files/gif/test.gif")

      assert_equal(400, file.width)
      assert_equal(400, file.height)
      assert_equal(50_679, file.file_size)
      assert_equal(:gif, file.file_ext)
      assert_equal("image/gif", file.mime_type)
      assert_equal("1e2edf6bdbd971d8c3cc4da0f98f38ab", file.md5)
      assert_equal("446ddbb45f40265e565efbc8229d5eea", file.pixel_hash)
      assert_equal(false, file.is_corrupt?)
      assert_equal(true, file.is_supported?)
      assert_equal(false, file.is_animated?)
      assert_nil(file.duration)
      assert_equal(1, file.frame_count)
      assert_nil(file.frame_rate)
      assert_equal({
        "File:FileType" => "GIF",
        "GIF:GIFVersion" => "89a",
        "GIF:ImageWidth" => 400,
        "GIF:ImageHeight" => 400,
        "GIF:HasColorMap" => "Yes",
        "GIF:ColorResolutionDepth" => 6,
        "GIF:BitsPerPixel" => 6,
        "GIF:BackgroundColor" => 0,
      }, file.metadata.to_h)
    end
  end

  context "another animated GIF" do
    should "be parsed correctly" do
      file = MediaFile.open("test/files/gif/test-animated-400x281.gif")

      assert_equal(400, file.width)
      assert_equal(281, file.height)
      assert_equal(16_454, file.file_size)
      assert_equal(:gif, file.file_ext)
      assert_equal("image/gif", file.mime_type)
      assert_equal("86111e25a4d51e7eb5b7ac6ed29cf22c", file.md5)
      assert_equal("86111e25a4d51e7eb5b7ac6ed29cf22c", file.pixel_hash)
      assert_equal(false, file.is_corrupt?)
      assert_equal(true, file.is_supported?)
      assert_equal(true, file.is_animated?)
      assert_equal(1.0, file.duration)
      assert_equal(2, file.frame_count)
      assert_equal(2.0, file.frame_rate)
      assert_equal({
        "File:FileType" => "GIF",
        "GIF:GIFVersion" => "89a",
        "GIF:ImageWidth" => 400,
        "GIF:ImageHeight" => 281,
        "GIF:HasColorMap" => "Yes",
        "GIF:ColorResolutionDepth" => 6,
        "GIF:BitsPerPixel" => 6,
        "GIF:BackgroundColor" => 47,
        "GIF:AnimationIterations" => "Infinite",
        "GIF:TransparentColor" => 47,
        "GIF:FrameCount" => 2,
        "GIF:Duration" => "1.00 s",
      }, file.metadata.to_h)
    end
  end

  context "yet another animated GIF" do
    should "be parsed correctly" do
      file = MediaFile.open("test/files/gif/test-animated-86x52.gif")

      assert_equal(86, file.width)
      assert_equal(52, file.height)
      assert_equal(1122, file.file_size)
      assert_equal(:gif, file.file_ext)
      assert_equal("image/gif", file.mime_type)
      assert_equal("77d89bda37ea3af09158ed3282f8334f", file.md5)
      assert_equal("77d89bda37ea3af09158ed3282f8334f", file.pixel_hash)
      assert_equal(false, file.is_corrupt?)
      assert_equal(true, file.is_supported?)
      assert_equal(true, file.is_animated?)
      assert_equal(0.4, file.duration)
      assert_equal(4, file.frame_count)
      assert_equal(10.0, file.frame_rate)
      assert_equal({
        "File:FileType" => "GIF",
        "GIF:GIFVersion" => "89a",
        "GIF:ImageWidth" => 86,
        "GIF:ImageHeight" => 52,
        "GIF:HasColorMap" => "Yes",
        "GIF:ColorResolutionDepth" => 5,
        "GIF:BitsPerPixel" => 5,
        "GIF:BackgroundColor" => 26,
        "GIF:AnimationIterations" => "Infinite",
        "GIF:TransparentColor" => 26,
        "GIF:FrameCount" => 4,
        "GIF:Duration" => "0.40 s",
      }, file.metadata.to_h)
    end
  end

  context "a corrupt static GIF" do
    should "be parsed correctly" do
      file = MediaFile.open("test/files/gif/corrupt-static.gif")

      assert_equal(575, file.width)
      assert_equal(800, file.height)
      assert_equal(40_524, file.file_size)
      assert_equal(:gif, file.file_ext)
      assert_equal("image/gif", file.mime_type)
      assert_equal("edf5df0fbbafb63c1690ed2ac415d148", file.md5)
      assert_equal("edf5df0fbbafb63c1690ed2ac415d148", file.pixel_hash)
      assert_equal(true, file.is_corrupt?)
      assert_equal(true, file.is_supported?)
      assert_equal(false, file.is_animated?)
      assert_nil(file.duration)
      assert_equal(1, file.frame_count)
      assert_nil(file.frame_rate)
      assert_equal({
        "File:FileType" => "GIF",
        "GIF:GIFVersion" => "89a",
        "GIF:ImageWidth" => 575,
        "GIF:ImageHeight" => 800,
        "GIF:HasColorMap" => "Yes",
        "GIF:ColorResolutionDepth" => 3,
        "GIF:BitsPerPixel" => 3,
        "GIF:BackgroundColor" => 0,
        "ExifTool:Error" => "File format error",
        "Vips:Error" => "libvips error",
      }, file.metadata.to_h)
    end
  end

  context "an animated GIF that ffmpeg detects with wrong duration" do
    should "be parsed correctly" do
      file = MediaFile.open("test/files/gif/test-animated-1.2s.gif")

      assert_equal(241, file.width)
      assert_equal(286, file.height)
      assert_equal(84_661, file.file_size)
      assert_equal(:gif, file.file_ext)
      assert_equal("image/gif", file.mime_type)
      assert_equal("b1a5600b05e5c3ba928d3d0c449cdb51", file.md5)
      assert_equal("b1a5600b05e5c3ba928d3d0c449cdb51", file.pixel_hash)
      assert_equal(false, file.is_corrupt?)
      assert_equal(true, file.is_supported?)
      assert_equal(true, file.is_animated?)
      assert_equal(1.2, file.duration)
      assert_equal(12, file.frame_count)
      assert_equal(10.0, file.frame_rate)
      assert_equal({
        "File:FileType" => "GIF",
        "GIF:GIFVersion" => "89a",
        "GIF:ImageWidth" => 241,
        "GIF:ImageHeight" => 286,
        "GIF:HasColorMap" => "Yes",
        "GIF:ColorResolutionDepth" => 5,
        "GIF:BitsPerPixel" => 7,
        "GIF:BackgroundColor" => 74,
        "GIF:AnimationIterations" => "Infinite",
        "GIF:TransparentColor" => 127,
        "GIF:FrameCount" => 12,
        "GIF:Duration" => "0.12 s", # XXX wrong value from ffmpeg 7.1
      }, file.metadata.to_h)
    end
  end

  context "another animated GIF that ffmpeg detects with wrong duration" do
    should "be parsed correctly" do
      file = MediaFile.open("test/files/gif/test-animated-3.35s.gif")

      assert_equal(241, file.width)
      assert_equal(178, file.height)
      assert_equal(97_782, file.file_size)
      assert_equal(:gif, file.file_ext)
      assert_equal("image/gif", file.mime_type)
      assert_equal("19edaa531608a8cb88ba6218ba0be056", file.md5)
      assert_equal("19edaa531608a8cb88ba6218ba0be056", file.pixel_hash)
      assert_equal(false, file.is_corrupt?)
      assert_equal(true, file.is_supported?)
      assert_equal(true, file.is_animated?)
      assert_equal(3.35, file.duration)
      assert_equal(47, file.frame_count)
      assert_equal(14.029850746268655, file.frame_rate)
      assert_equal({
        "File:FileType" => "GIF",
        "GIF:GIFVersion" => "89a",
        "GIF:ImageWidth" => 241,
        "GIF:ImageHeight" => 178,
        "GIF:HasColorMap" => "Yes",
        "GIF:ColorResolutionDepth" => 5,
        "GIF:BitsPerPixel" => 5,
        "GIF:BackgroundColor" => 255,
        "GIF:AnimationIterations" => "Infinite",
        "GIF:TransparentColor" => 28,
        "GIF:FrameCount" => 47,
        "GIF:Duration" => "1.37 s", # XXX wrong value from ffmpeg 7.1
      }, file.metadata.to_h)
    end
  end

  context "an animated GIF that loops once" do
    should "be parsed correctly" do
      file = MediaFile.open("test/files/gif/test-animated-86x52-loop-1.gif")

      assert_equal(86, file.width)
      assert_equal(52, file.height)
      assert_equal(1102, file.file_size)
      assert_equal(:gif, file.file_ext)
      assert_equal("image/gif", file.mime_type)
      assert_equal("ef253e042e4361c42e0364c9cc604884", file.md5)
      assert_equal("ef253e042e4361c42e0364c9cc604884", file.pixel_hash)
      assert_equal(false, file.is_corrupt?)
      assert_equal(true, file.is_supported?)
      assert_equal(true, file.is_animated?)
      assert_equal(0.4, file.duration)
      assert_equal(4, file.frame_count)
      assert_equal(10.0, file.frame_rate)
      assert_equal({
        "File:FileType" => "GIF",
        "GIF:GIFVersion" => "89a",
        "GIF:ImageWidth" => 86,
        "GIF:ImageHeight" => 52,
        "GIF:HasColorMap" => "Yes",
        "GIF:ColorResolutionDepth" => 8,
        "GIF:BitsPerPixel" => 5,
        "GIF:BackgroundColor" => 0,
        "GIF:TransparentColor" => 26,
        "GIF:FrameCount" => 4,
        "GIF:Duration" => "0.40 s",
      }, file.metadata.to_h)
    end
  end

  context "an animated GIF that loops twice" do
    should "be parsed correctly" do
      file = MediaFile.open("test/files/gif/test-animated-86x52-loop-2.gif")

      assert_equal(86, file.width)
      assert_equal(52, file.height)
      assert_equal(1121, file.file_size)
      assert_equal(:gif, file.file_ext)
      assert_equal("image/gif", file.mime_type)
      assert_equal("8bdff44c32f8150c1f315172f09ed0da", file.md5)
      assert_equal("8bdff44c32f8150c1f315172f09ed0da", file.pixel_hash)
      assert_equal(false, file.is_corrupt?)
      assert_equal(true, file.is_supported?)
      assert_equal(true, file.is_animated?)
      assert_equal(0.4, file.duration)
      assert_equal(4, file.frame_count)
      assert_equal(10.0, file.frame_rate)
      assert_equal({
        "File:FileType" => "GIF",
        "GIF:GIFVersion" => "89a",
        "GIF:ImageWidth" => 86,
        "GIF:ImageHeight" => 52,
        "GIF:HasColorMap" => "Yes",
        "GIF:ColorResolutionDepth" => 8,
        "GIF:BitsPerPixel" => 5,
        "GIF:BackgroundColor" => 0,
        "GIF:AnimationIterations" => 1,
        "GIF:TransparentColor" => 26,
        "GIF:FrameCount" => 4,
        "GIF:Duration" => "0.40 s",
      }, file.metadata.to_h)
    end
  end

  context "a corrupt animated GIF" do
    should "be parsed correctly" do
      file = MediaFile.open("test/files/gif/test-corrupt.gif")

      assert_equal(475, file.width)
      assert_equal(600, file.height)
      assert_equal(52_645, file.file_size)
      assert_equal(:gif, file.file_ext)
      assert_equal("image/gif", file.mime_type)
      assert_equal("10c6d2a8934a6efacb8b864a512e0f74", file.md5)
      assert_equal("10c6d2a8934a6efacb8b864a512e0f74", file.pixel_hash)
      assert_equal(true, file.is_corrupt?)
      assert_equal(true, file.is_supported?)
      assert_equal(false, file.is_animated?)
      assert_nil(file.duration)
      assert_equal(1, file.frame_count)
      assert_nil(file.frame_rate)
      assert_equal({
        "File:FileType" => "GIF",
        "GIF:GIFVersion" => "89a",
        "GIF:ImageWidth" => 475,
        "GIF:ImageHeight" => 600,
        "GIF:HasColorMap" => "Yes",
        "GIF:ColorResolutionDepth" => 4,
        "GIF:BitsPerPixel" => 4,
        "GIF:BackgroundColor" => 0,
        "ExifTool:Error" => "File format error",
        "Vips:Error" => "libvips error",
      }, file.metadata.to_h)
    end
  end

  context "a static GIF" do
    should "be parsed correctly" do
      file = MediaFile.open("test/files/gif/test-static-32x32.gif")

      assert_equal(32, file.width)
      assert_equal(32, file.height)
      assert_equal(408, file.file_size)
      assert_equal(:gif, file.file_ext)
      assert_equal("image/gif", file.mime_type)
      assert_equal("ab59748c2e84717552dca68feaac58cb", file.md5)
      assert_equal("d42cd8553aa008b4ef9bc253ff4f1239", file.pixel_hash)
      assert_equal(false, file.is_corrupt?)
      assert_equal(true, file.is_supported?)
      assert_equal(false, file.is_animated?)
      assert_nil(file.duration)
      assert_equal(1, file.frame_count)
      assert_nil(file.frame_rate)
      assert_equal({
        "File:FileType" => "GIF",
        "GIF:GIFVersion" => "89a",
        "GIF:ImageWidth" => 32,
        "GIF:ImageHeight" => 32,
        "GIF:HasColorMap" => "Yes",
        "GIF:ColorResolutionDepth" => 5,
        "GIF:BitsPerPixel" => 5,
        "GIF:BackgroundColor" => 25,
        "GIF:TransparentColor" => 25,
      }, file.metadata.to_h)
    end
  end

  context "a very tall GIF" do
    should_when_fixed "generate thumbnails at least 1 pixel wide for very tall GIFs (#7118)" do
      file_name = "test/files/gif/test-1x16500.gif"

      assert_not_equal([nil, nil], [preview_summary(file_name, format: :jpeg), preview_summary(file_name, format: :webp)])
    end

    should "be parsed correctly" do
      file = MediaFile.open("test/files/gif/test-1x16500.gif")

      assert_equal(1, file.width)
      assert_equal(16_500, file.height)
      assert_equal(19_506, file.file_size)
      assert_equal(:gif, file.file_ext)
      assert_equal("image/gif", file.mime_type)
      assert_equal("f59bf803368b4a12232516cbae82ebca", file.md5)
      assert_equal("b0eba4d4a1653f4e7ae16a8160b24190", file.pixel_hash)
      assert_equal(false, file.is_corrupt?)
      assert_equal(true, file.is_supported?)
      assert_equal(false, file.is_animated?)
      assert_nil(file.duration)
      assert_equal(1, file.frame_count)
      assert_nil(file.frame_rate)
      assert_equal({
        "File:FileType" => "GIF",
        "GIF:GIFVersion" => "89a",
        "GIF:ImageWidth" => 1,
        "GIF:ImageHeight" => 16_500,
        "GIF:HasColorMap" => "Yes",
        "GIF:ColorResolutionDepth" => 8,
        "GIF:BitsPerPixel" => 8,
        "GIF:BackgroundColor" => 0,
      }, file.metadata.to_h)
    end
  end

  context "a GIF with invalid LZW data" do
    should "be corrupt" do
      gif = File.binread("test/files/gif/test-static-32x32.gif")
      gif[-40, 30] = "\xFF".b * 30

      with_media_file(gif) do |file|
        assert_equal(32, file.width)
        assert_equal(32, file.height)
        assert_equal(408, file.file_size)
        assert_equal(:gif, file.file_ext)
        assert_equal("image/gif", file.mime_type)
        assert_equal("4195eb252d1b618c1d826f6bfa9fd8a8", file.md5)
        assert_equal("4195eb252d1b618c1d826f6bfa9fd8a8", file.pixel_hash)
        assert_equal(true, file.is_corrupt?)
        assert_equal(true, file.is_supported?)
        assert_equal(false, file.is_animated?)
        assert_nil(file.duration)
        assert_equal(1, file.frame_count)
        assert_nil(file.frame_rate)
        assert_equal({
          "File:FileType" => "GIF",
          "GIF:GIFVersion" => "89a",
          "GIF:ImageWidth" => 32,
          "GIF:ImageHeight" => 32,
          "GIF:HasColorMap" => "Yes",
          "GIF:ColorResolutionDepth" => 5,
          "GIF:BitsPerPixel" => 5,
          "GIF:BackgroundColor" => 25,
          "GIF:TransparentColor" => 25,
          "ExifTool:Error" => "Unknown file type",
          "Vips:Error" => "libvips error",
        }, file.metadata.to_h)
      end
    end
  end

  context "a GIF with other data after the trailer" do
    should "have the same pixel hash as without it" do
      with_media_file(File.binread("test/files/gif/test-static-32x32.gif") + File.binread("test/files/archive/directory.zip")) do |file|
        assert_equal(32, file.width)
        assert_equal(32, file.height)
        assert_equal(906, file.file_size)
        assert_equal(:gif, file.file_ext)
        assert_equal("image/gif", file.mime_type)
        assert_equal("8dbc2ac973e0a3bbde60ea86c40c2c01", file.md5)
        assert_equal("d42cd8553aa008b4ef9bc253ff4f1239", file.pixel_hash)
        assert_equal(false, file.is_corrupt?)
        assert_equal(true, file.is_supported?)
        assert_equal(false, file.is_animated?)
        assert_nil(file.duration)
        assert_equal(1, file.frame_count)
        assert_nil(file.frame_rate)
        assert_equal({
          "File:FileType" => "GIF",
          "GIF:GIFVersion" => "89a",
          "GIF:ImageWidth" => 32,
          "GIF:ImageHeight" => 32,
          "GIF:HasColorMap" => "Yes",
          "GIF:ColorResolutionDepth" => 5,
          "GIF:BitsPerPixel" => 5,
          "GIF:BackgroundColor" => 25,
          "GIF:TransparentColor" => 25,
        }, file.metadata.to_h)
      end
    end
  end
end
