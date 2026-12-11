require "test_helper"

class MediaFileSwfTest < ActiveSupport::TestCase
  context "Previews" do
    should "be generated properly" do
      should_generate_previews(
        "swf",
        "test/files/swf/compressed.swf" => nil,
        "test/files/swf/test-lzma.swf" => nil,
      )
    end

    should "be generated properly as WebP" do
      should_generate_previews(
        "swf",
        format: :webp,
        "test/files/swf/compressed.swf" => nil,
        "test/files/swf/test-lzma.swf" => nil,
      )
    end
  end

  context "a SWF flash file" do
    should "be parsed correctly" do
      file = MediaFile.open("test/files/swf/compressed.swf")

      assert_equal(608, file.width)
      assert_equal(757, file.height)
      assert_equal(59_429, file.file_size)
      assert_equal(:swf, file.file_ext)
      assert_equal("application/x-shockwave-flash", file.mime_type)
      assert_equal("1f9a43dbebb2195a8f7d9e0eede51e4b", file.md5)
      assert_equal("1f9a43dbebb2195a8f7d9e0eede51e4b", file.pixel_hash)
      assert_equal(false, file.is_corrupt?)
      assert_equal(true, file.is_supported?)
      assert_equal(false, file.is_animated?)
      assert_nil(file.duration)
      assert_nil(file.frame_count)
      assert_nil(file.frame_rate)
      assert_equal({
        "File:FileType" => "SWF",
        "Flash:FlashVersion" => 8,
        "Flash:Compressed" => true,
        "Flash:ImageWidth" => 607.6,
        "Flash:ImageHeight" => 756.6,
        "Flash:FrameRate" => 25,
        "Flash:FrameCount" => 1,
        "Flash:Duration" => "0.04 s",
        "Flash:FlashAttributes" => "(none)",
      }, file.metadata.to_h)
    end
  end

  context "an uncompressed SWF" do
    should "be parsed correctly" do
      swf = File.binread("test/files/swf/compressed.swf")
      uncompressed = "FWS#{swf[3, 5]}#{Zlib::Inflate.inflate(swf[8..])}"

      with_media_file(uncompressed) do |file|
        assert_equal(608, file.width)
        assert_equal(757, file.height)
        assert_equal(111_863, file.file_size)
        assert_equal(:swf, file.file_ext)
        assert_equal("application/x-shockwave-flash", file.mime_type)
        assert_equal("9fae6f110166da867816be6a99db157a", file.md5)
        assert_equal("9fae6f110166da867816be6a99db157a", file.pixel_hash)
        assert_equal(false, file.is_corrupt?)
        assert_equal(true, file.is_supported?)
        assert_equal(false, file.is_animated?)
        assert_nil(file.duration)
        assert_nil(file.frame_count)
        assert_nil(file.frame_rate)
        assert_equal({
          "File:FileType" => "SWF",
          "Flash:FlashVersion" => 8,
          "Flash:Compressed" => false,
          "Flash:ImageWidth" => 607.6,
          "Flash:ImageHeight" => 756.6,
          "Flash:FrameRate" => 25,
          "Flash:FrameCount" => 1,
          "Flash:Duration" => "0.04 s",
          "Flash:FlashAttributes" => "(none)",
        }, file.metadata.to_h)
      end
    end
  end

  context "a SWF whose header gives the wrong file size" do
    should "be parsed correctly" do
      swf = File.binread("test/files/swf/compressed.swf")
      swf[4, 4] = [100_000_000].pack("V")

      with_media_file(swf) do |file|
        assert_equal(608, file.width)
        assert_equal(757, file.height)
        assert_equal(59_429, file.file_size)
        assert_equal(:swf, file.file_ext)
        assert_equal("application/x-shockwave-flash", file.mime_type)
        assert_equal("c493c88be0af2b68ea8f64b285a74b21", file.md5)
        assert_equal("c493c88be0af2b68ea8f64b285a74b21", file.pixel_hash)
        assert_equal(false, file.is_corrupt?)
        assert_equal(true, file.is_supported?)
        assert_equal(false, file.is_animated?)
        assert_nil(file.duration)
        assert_nil(file.frame_count)
        assert_nil(file.frame_rate)
        assert_equal({
          "File:FileType" => "SWF",
          "Flash:FlashVersion" => 8,
          "Flash:Compressed" => true,
          "Flash:ImageWidth" => 607.6,
          "Flash:ImageHeight" => 756.6,
          "Flash:FrameRate" => 25,
          "Flash:FrameCount" => 1,
          "Flash:Duration" => "0.04 s",
          "Flash:FlashAttributes" => "(none)",
        }, file.metadata.to_h)
      end
    end
  end

  context "a SWF without readable dimensions" do
    should "have no dimensions if it's truncated in the header" do
      with_media_file(File.binread("test/files/swf/compressed.swf")[0, 20]) do |file|
        assert_equal(0, file.width)
        assert_equal(0, file.height)
        assert_equal(20, file.file_size)
        assert_equal(:swf, file.file_ext)
        assert_equal("application/x-shockwave-flash", file.mime_type)
        assert_equal("a27d61b6e1b1e84693b0432d484b3b96", file.md5)
        assert_equal("a27d61b6e1b1e84693b0432d484b3b96", file.pixel_hash)
        assert_equal(false, file.is_corrupt?)
        assert_equal(true, file.is_supported?)
        assert_equal(false, file.is_animated?)
        assert_nil(file.duration)
        assert_nil(file.frame_count)
        assert_nil(file.frame_rate)
        assert_equal({
          "File:FileType" => "SWF",
          "Flash:FlashVersion" => 8,
          "Flash:Compressed" => true,
          "ExifTool:Warning" => "Error inflating compressed Flash data",
        }, file.metadata.to_h)
      end
    end

    should "have no dimensions if its zlib stream is corrupt" do
      swf = File.binread("test/files/swf/compressed.swf")
      swf[8, 16] = "\xFF".b * 16

      with_media_file(swf) do |file|
        assert_equal(0, file.width)
        assert_equal(0, file.height)
        assert_equal(59_429, file.file_size)
        assert_equal(:swf, file.file_ext)
        assert_equal("application/x-shockwave-flash", file.mime_type)
        assert_equal("a6c717fe72fc774f09e51af9481ae0c1", file.md5)
        assert_equal("a6c717fe72fc774f09e51af9481ae0c1", file.pixel_hash)
        assert_equal(false, file.is_corrupt?)
        assert_equal(true, file.is_supported?)
        assert_equal(false, file.is_animated?)
        assert_nil(file.duration)
        assert_nil(file.frame_count)
        assert_nil(file.frame_rate)
        assert_equal({
          "File:FileType" => "SWF",
          "Flash:FlashVersion" => 8,
          "Flash:Compressed" => true,
          "ExifTool:Warning" => "Error inflating compressed Flash data",
        }, file.metadata.to_h)
      end
    end

    should "have no dimensions if it's compressed with LZMA" do
      file = MediaFile.open("test/files/swf/test-lzma.swf")

      assert_equal(0, file.width)
      assert_equal(0, file.height)
      assert_equal(40, file.file_size)
      assert_equal(:swf, file.file_ext)
      assert_equal("application/x-shockwave-flash", file.mime_type)
      assert_equal("dc2160cef4650b71a7a866d3d9c73df3", file.md5)
      assert_equal("dc2160cef4650b71a7a866d3d9c73df3", file.pixel_hash)
      assert_equal(false, file.is_corrupt?)
      assert_equal(true, file.is_supported?)
      assert_equal(false, file.is_animated?)
      assert_nil(file.duration)
      assert_nil(file.frame_count)
      assert_nil(file.frame_rate)
      assert_equal({
        "ExifTool:Error" => "File format error",
      }, file.metadata.to_h)
    end
  end
end
