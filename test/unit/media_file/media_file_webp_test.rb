require "test_helper"
require "vips"

class MediaFileWebpTest < ActiveSupport::TestCase
  context "Pixel hashes" do
    should "stay the same" do
      should_have_pixel_hashes(
        "webp",
        "test/files/webp/2_webp_a.webp" => "84039ce251a945b5dfd888268b49709f",
        "test/files/webp/2_webp_ll.webp" => "39225408c7673a19a5c69f596c0d1032",
        "test/files/webp/Exif2.webp" => "96d0f06ba512efea2de7bda8b5775106",
        "test/files/webp/Exif6.webp" => "4811ad7d928dbf069ef991bb3051d7f6",
        "test/files/webp/fjord.webp" => "3fc1c886c264b8dd6a80222d8a5ebde2",
        "test/files/webp/lossless1.webp" => "fd52591b61fc34192d7c337fa024bf12",
        "test/files/webp/lossy_alpha1.webp" => "c5c77aff5b4015d3416817d12c2c2377",
        "test/files/webp/nyancat.webp" => "f9961d54b2290c36ad3e54995d9d2dcf",
        "test/files/webp/test-6000x4000.webp" => "9b5c168fd91cb44effa9613d62883748",
        "test/files/webp/test-p3-profile.webp" => "f27b47c6363af06081ad13106dc88840",
        "test/files/webp/test.webp" => "3d9213ea387706db93f0b39247d77573",
        "test/files/webp/truncated.webp" => "ef85c9fdee9f8419ce6a832440b79087",
      )
    end
  end

  context "Previews" do
    should "be generated properly" do
      should_generate_previews(
        "webp",
        "test/files/webp/2_webp_a.webp" => [147, 150, "2a1c65258494c447ea026c04ae85350c"],
        "test/files/webp/2_webp_ll.webp" => [147, 150, "7a8c8ed338849b36543bdf0d9a2e4230"],
        "test/files/webp/Exif2.webp" => [150, 100, "91be6db5c38df446e6ab58d4e68bb6f6"],
        "test/files/webp/Exif6.webp" => [100, 150, "6dd3a521c7f0a5eb2ee6a5434d7f976e"],
        "test/files/webp/fjord.webp" => [150, 100, "90e2538fc83d51f5ccf84c5887a35e5f"],
        "test/files/webp/lossless1.webp" => [150, 46, "a28dbaf0962fd276c29921fd044e8a40"],
        "test/files/webp/lossy_alpha1.webp" => [150, 46, "2c36503197cce0a92d65950a91ad2cae"],
        "test/files/webp/nyancat.webp" => [150, 150, "93b7e41c7c7c58ff6e597757a5f693f7"],
        "test/files/webp/test-6000x4000.webp" => [150, 100, "3f2de228a99bd5652dcedfa32a1bb09c"],
        "test/files/webp/test-p3-profile.webp" => [64, 48, "a99cc8268610033466fa7c2365e2f60e"],
        "test/files/webp/test.webp" => [128, 128, "682e1ab8f62b408304402f3a52265764"],
        "test/files/webp/truncated.webp" => nil,
      )
    end

    should "be generated properly as WebP" do
      should_generate_previews(
        "webp",
        format: :webp,
        "test/files/webp/2_webp_a.webp" => [386, 395, "fe56cedcdc87e91faf8b11514b11ae51"],
        "test/files/webp/2_webp_ll.webp" => [386, 395, "5abe49a8dbde291c77ba89929ab43e76"],
        "test/files/webp/Exif2.webp" => [640, 427, "7edb2b78d1462df8104ea81b79d77ecd"],
        "test/files/webp/Exif6.webp" => [427, 640, "86cbb373a9bba6009aeafacbd75a377f"],
        "test/files/webp/fjord.webp" => [550, 368, "b3e2751c447c82cb702452c7c475ce3d"],
        "test/files/webp/lossless1.webp" => [720, 221, "dda489a8cd2b37e90f8ffc6df87d665f"],
        "test/files/webp/lossy_alpha1.webp" => [720, 221, "1ed211cdb16eb035d1c7f859d26f3a1b"],
        "test/files/webp/nyancat.webp" => [400, 400, "d6da6d85821434ae9094a11691d75df5"],
        "test/files/webp/test-6000x4000.webp" => [720, 480, "60f8a85a778f16a05c5f5516cccf7a84"],
        "test/files/webp/test-p3-profile.webp" => [64, 48, "fb7216c1c668a6f892b81e95a5841f7b"],
        "test/files/webp/test.webp" => [128, 128, "77ea6d7503939805be17c0f1308184d7"],
        "test/files/webp/truncated.webp" => nil,
      )
    end
  end

  context "Generated WebPs" do
    should "have the right pixel hashes" do
      assert_generated_pixel_hash("426c0801915416ffce6b6e855b629259", "webp", "rgba", lossless: true)
      assert_generated_pixel_hash("de15b4eb90ae36402defb999c01cae16", "webp", "rgba")

      # Big images test that the whole image is hashed.
      assert_generated_pixel_hash("9e0640d4ad35e114c563fbbb505e019f", "webp", "rgb", size: [6000, 4000], lossless: true)
      assert_generated_pixel_hash("80f81cee0f43c097f235a915d5339474", "webp", "rgb", size: [6000, 4000])

      # WebP has no greyscale mode, so libvips saves grey images as RGB.
      # assert_generated_pixel_hash("dc1c845d8b8c3b818eba1078cc9ed294", "webp", "grey", lossless: true)

      # These options only change how the image is encoded, not how it's decoded.
      # assert_generated_pixel_hash("ef1460124f17f5228497c6393d0a55bc", "webp", "rgb", near_lossless: true)
      # assert_generated_pixel_hash("318a2ae0155fe70ed308e5c266c0e102", "webp", "rgb", smart_subsample: true)
      # assert_generated_pixel_hash("f8cde607309589bbe07c32763bf2037a", "webp", "rgba", alpha_q: 50)
    end
  end

  context "a normal WebP file" do
    should "be parsed correctly" do
      file = MediaFile.open("test/files/webp/test.webp")

      assert_equal(128, file.width)
      assert_equal(128, file.height)
      assert_equal(4928, file.file_size)
      assert_equal(:webp, file.file_ext)
      assert_equal("image/webp", file.mime_type)
      assert_equal("ddf8da7d873240cffeb0f617f5b9b69d", file.md5)
      assert_equal("3d9213ea387706db93f0b39247d77573", file.pixel_hash)
      assert_equal(false, file.is_corrupt?)
      assert_equal(true, file.is_supported?)
      assert_equal(false, file.is_animated?)
      assert_nil(file.duration)
      assert_nil(file.frame_count)
      assert_nil(file.frame_rate)
      assert_equal({
        "File:FileType" => "WEBP",
        "RIFF:VP8Version" => "0 (bicubic reconstruction, normal loop)",
        "RIFF:ImageWidth" => 128,
        "RIFF:HorizontalScale" => 0,
        "RIFF:ImageHeight" => 128,
        "RIFF:VerticalScale" => 0,
      }, file.metadata.to_h)
    end
  end

  context "a normal lossy WebP file" do
    should "be parsed correctly" do
      file = MediaFile.open("test/files/webp/fjord.webp")

      assert_equal(550, file.width)
      assert_equal(368, file.height)
      assert_equal(30_320, file.file_size)
      assert_equal(:webp, file.file_ext)
      assert_equal("image/webp", file.mime_type)
      assert_equal("0e2687e3a6c95084e6ce912aa45d3803", file.md5)
      assert_equal("3fc1c886c264b8dd6a80222d8a5ebde2", file.pixel_hash)
      assert_equal(false, file.is_corrupt?)
      assert_equal(true, file.is_supported?)
      assert_equal(false, file.is_animated?)
      assert_nil(file.duration)
      assert_nil(file.frame_count)
      assert_nil(file.frame_rate)
      assert_equal({
        "File:FileType" => "WEBP",
        "RIFF:VP8Version" => "1 (bilinear reconstruction, simple loop)",
        "RIFF:ImageWidth" => 550,
        "RIFF:HorizontalScale" => 0,
        "RIFF:ImageHeight" => 368,
        "RIFF:VerticalScale" => 0,
      }, file.metadata.to_h)
    end
  end

  context "a lossless WebP file" do
    should "be parsed correctly" do
      file = MediaFile.open("test/files/webp/lossless1.webp")

      assert_equal(1000, file.width)
      assert_equal(307, file.height)
      assert_equal(15_368, file.file_size)
      assert_equal(:webp, file.file_ext)
      assert_equal("image/webp", file.mime_type)
      assert_equal("31c6e080cf753d20ce25253249cf47c8", file.md5)
      assert_equal("fd52591b61fc34192d7c337fa024bf12", file.pixel_hash)
      assert_equal(false, file.is_corrupt?)
      assert_equal(true, file.is_supported?)
      assert_equal(false, file.is_animated?)
      assert_nil(file.duration)
      assert_nil(file.frame_count)
      assert_nil(file.frame_rate)
      assert_equal({
        "File:FileType" => "WEBP (lossless)",
        "RIFF:ImageWidth" => 1000,
        "RIFF:ImageHeight" => 307,
        "RIFF:AlphaIsUsed" => "Yes",
      }, file.metadata.to_h)
    end
  end

  context "a WebP file with an alpha channel" do
    should "be parsed correctly" do
      file = MediaFile.open("test/files/webp/2_webp_a.webp")

      assert_equal(386, file.width)
      assert_equal(395, file.height)
      assert_equal(14_082, file.file_size)
      assert_equal(:webp, file.file_ext)
      assert_equal("image/webp", file.mime_type)
      assert_equal("68269516f9121935d7f087028b8808b8", file.md5)
      assert_equal("84039ce251a945b5dfd888268b49709f", file.pixel_hash)
      assert_equal(false, file.is_corrupt?)
      assert_equal(true, file.is_supported?)
      assert_equal(false, file.is_animated?)
      assert_nil(file.duration)
      assert_nil(file.frame_count)
      assert_nil(file.frame_rate)
      assert_equal({
        "File:FileType" => "Extended WEBP",
        "RIFF:WebP_Flags" => "Alpha",
        "RIFF:ImageWidth" => 386,
        "RIFF:ImageHeight" => 395,
        "RIFF:AlphaPreprocessing" => "Level Reduction",
        "RIFF:AlphaFiltering" => "Horizontal",
        "RIFF:AlphaCompression" => "Lossless",
        "RIFF:VP8Version" => "0 (bicubic reconstruction, normal loop)",
        "RIFF:HorizontalScale" => 0,
        "RIFF:VerticalScale" => 0,
      }, file.metadata.to_h)
    end
  end

  context "a lossy WebP file with an alpha channel" do
    should "be parsed correctly" do
      file = MediaFile.open("test/files/webp/lossy_alpha1.webp")

      assert_equal(1000, file.width)
      assert_equal(307, file.height)
      assert_equal(19_478, file.file_size)
      assert_equal(:webp, file.file_ext)
      assert_equal("image/webp", file.mime_type)
      assert_equal("ccfaf36ce6e5b66de46559084f105492", file.md5)
      assert_equal("c5c77aff5b4015d3416817d12c2c2377", file.pixel_hash)
      assert_equal(false, file.is_corrupt?)
      assert_equal(true, file.is_supported?)
      assert_equal(false, file.is_animated?)
      assert_nil(file.duration)
      assert_nil(file.frame_count)
      assert_nil(file.frame_rate)
      assert_equal({
        "File:FileType" => "Extended WEBP",
        "RIFF:WebP_Flags" => "Alpha",
        "RIFF:ImageWidth" => 1000,
        "RIFF:ImageHeight" => 307,
        "RIFF:AlphaPreprocessing" => "Level Reduction",
        "RIFF:AlphaFiltering" => "Horizontal",
        "RIFF:AlphaCompression" => "Lossless",
        "RIFF:VP8Version" => "1 (bilinear reconstruction, simple loop)",
        "RIFF:HorizontalScale" => 0,
        "RIFF:VerticalScale" => 0,
      }, file.metadata.to_h)
    end
  end

  context "a lossless WebP file with an alpha channel" do
    should "be parsed correctly" do
      file = MediaFile.open("test/files/webp/2_webp_ll.webp")

      assert_equal(386, file.width)
      assert_equal(395, file.height)
      assert_equal(27_650, file.file_size)
      assert_equal(:webp, file.file_ext)
      assert_equal("image/webp", file.mime_type)
      assert_equal("291654feb88606970e927f32b08e2621", file.md5)
      assert_equal("39225408c7673a19a5c69f596c0d1032", file.pixel_hash)
      assert_equal(false, file.is_corrupt?)
      assert_equal(true, file.is_supported?)
      assert_equal(false, file.is_animated?)
      assert_nil(file.duration)
      assert_nil(file.frame_count)
      assert_nil(file.frame_rate)
      assert_equal({
        "File:FileType" => "WEBP (lossless)",
        "RIFF:ImageWidth" => 386,
        "RIFF:ImageHeight" => 395,
        "RIFF:AlphaIsUsed" => "Yes",
      }, file.metadata.to_h)
    end
  end

  context "a WebP file with an EXIF orientation of 2" do
    should "be parsed correctly" do
      file = MediaFile.open("test/files/webp/Exif2.webp")

      assert_equal(640, file.width)
      assert_equal(427, file.height)
      assert_equal(62_274, file.file_size)
      assert_equal(:webp, file.file_ext)
      assert_equal("image/webp", file.mime_type)
      assert_equal("f0c76f9c5511d1868c6ae80dc29be0d9", file.md5)
      assert_equal("96d0f06ba512efea2de7bda8b5775106", file.pixel_hash)
      assert_equal(false, file.is_corrupt?)
      assert_equal(true, file.is_supported?)
      assert_equal(false, file.is_animated?)
      assert_nil(file.duration)
      assert_nil(file.frame_count)
      assert_nil(file.frame_rate)
      assert_equal({
        "File:FileType" => "Extended WEBP",
        "File:ExifByteOrder" => "Little-endian (Intel, II)",
        "RIFF:WebP_Flags" => "EXIF",
        "RIFF:ImageWidth" => 640,
        "RIFF:ImageHeight" => 427,
        "RIFF:VP8Version" => "0 (bicubic reconstruction, normal loop)",
        "RIFF:HorizontalScale" => 0,
        "RIFF:VerticalScale" => 0,
        "IFD0:Orientation" => "Mirror horizontal",
      }, file.metadata.to_h)
    end

    should "should have its rotation ignored like browsers do" do
      assert_equal(false, MediaFile.open("test/files/webp/Exif2.webp").metadata.is_rotated?)
    end
  end

  context "a WebP file with an EXIF orientation of 6" do
    should "be parsed correctly" do
      file = MediaFile.open("test/files/webp/Exif6.webp")

      assert_equal(427, file.width)
      assert_equal(640, file.height)
      assert_equal(61_968, file.file_size)
      assert_equal(:webp, file.file_ext)
      assert_equal("image/webp", file.mime_type)
      assert_equal("0aaf50e75b4e5e340d011a5fece876cb", file.md5)
      assert_equal("4811ad7d928dbf069ef991bb3051d7f6", file.pixel_hash)
      assert_equal(false, file.is_corrupt?)
      assert_equal(true, file.is_supported?)
      assert_equal(false, file.is_animated?)
      assert_nil(file.duration)
      assert_nil(file.frame_count)
      assert_nil(file.frame_rate)
      assert_equal({
        "File:FileType" => "Extended WEBP",
        "File:ExifByteOrder" => "Little-endian (Intel, II)",
        "RIFF:WebP_Flags" => "EXIF",
        "RIFF:ImageWidth" => 427,
        "RIFF:ImageHeight" => 640,
        "RIFF:VP8Version" => "0 (bicubic reconstruction, normal loop)",
        "RIFF:HorizontalScale" => 0,
        "RIFF:VerticalScale" => 0,
        "IFD0:Orientation" => "Rotate 90 CW",
      }, file.metadata.to_h)
    end

    should "should have its rotation ignored like browsers do" do
      assert_equal(false, MediaFile.open("test/files/webp/Exif2.webp").metadata.is_rotated?)
    end
  end

  context "an animated WebP file that has wrong duration in some ffmpeg versions" do
    should "be parsed correctly" do
      file = MediaFile.open("test/files/webp/nyancat.webp")

      assert_equal(400, file.width)
      assert_equal(400, file.height)
      assert_equal(37_342, file.file_size)
      assert_equal(:webp, file.file_ext)
      assert_equal("image/webp", file.mime_type)
      assert_equal("f9961d54b2290c36ad3e54995d9d2dcf", file.md5)
      assert_equal("f9961d54b2290c36ad3e54995d9d2dcf", file.pixel_hash)
      assert_equal(false, file.is_corrupt?)
      assert_equal(true, file.is_supported?)
      assert_equal(true, file.is_animated?)
      assert_equal(0.84, file.duration)
      assert_equal(12, file.frame_count)
      assert_equal(14.285714285714286, file.frame_rate)
      assert_equal({
        "File:FileType" => "Extended WEBP",
        "RIFF:WebP_Flags" => "Animation, Alpha",
        "RIFF:ImageWidth" => 400,
        "RIFF:ImageHeight" => 400,
        "RIFF:BackgroundColor" => "0 0 0 255",
        "RIFF:AnimationLoopCount" => "inf",
        "RIFF:Duration" => "0.84 s",
      }, file.metadata.to_h)
    end
  end

  context "a truncated, corrupt WebP file" do
    should "be parsed correctly" do
      file = MediaFile.open("test/files/webp/truncated.webp")

      assert_equal(800, file.width)
      assert_equal(1067, file.height)
      assert_equal(1024, file.file_size)
      assert_equal(:webp, file.file_ext)
      assert_equal("image/webp", file.mime_type)
      assert_equal("ef85c9fdee9f8419ce6a832440b79087", file.md5)
      assert_equal("ef85c9fdee9f8419ce6a832440b79087", file.pixel_hash)
      assert_equal(true, file.is_corrupt?)
      assert_equal(true, file.is_supported?)
      assert_equal(false, file.is_animated?)
      assert_nil(file.duration)
      assert_nil(file.frame_count)
      assert_nil(file.frame_rate)
      assert_equal({
        "File:FileType" => "Extended WEBP",
        "RIFF:WebP_Flags" => "ICC Profile",
        "RIFF:ImageWidth" => 800,
        "RIFF:ImageHeight" => 1067,
        "ICC-header:ProfileCMMType" => "Apple Computer Inc.",
        "ICC-header:ProfileVersion" => "4.0.0",
        "ICC-header:ProfileClass" => "Display Device Profile",
        "ICC-header:ColorSpaceData" => "RGB ",
        "ICC-header:ProfileConnectionSpace" => "XYZ ",
        "ICC-header:ProfileDateTime" => "2017:07:07 13:22:32",
        "ICC-header:ProfileFileSignature" => "acsp",
        "ICC-header:PrimaryPlatform" => "Apple Computer Inc.",
        "ICC-header:CMMFlags" => "Not Embedded, Independent",
        "ICC-header:DeviceManufacturer" => "Apple Computer Inc.",
        "ICC-header:DeviceModel" => "",
        "ICC-header:DeviceAttributes" => "Reflective, Glossy, Positive, Color",
        "ICC-header:RenderingIntent" => "Perceptual",
        "ICC-header:ConnectionSpaceIlluminant" => "0.9642 1 0.82491",
        "ICC-header:ProfileCreator" => "Apple Computer Inc.",
        "ICC-header:ProfileID" => "ca1a9582257f104d389913d5d1ea1582",
        "ICC_Profile:ProfileDescription" => "Display P3",
        "ICC_Profile:ProfileCopyright" => "Copyright Apple Inc., 2017",
        "ICC_Profile:MediaWhitePoint" => "0.95045 1 1.08905",
        "ICC_Profile:RedMatrixColumn" => "0.51512 0.2412 -0.00105",
        "ICC_Profile:GreenMatrixColumn" => "0.29198 0.69225 0.04189",
        "ICC_Profile:BlueMatrixColumn" => "0.1571 0.06657 0.78407",
        "ICC_Profile:ChromaticAdaptation" => "1.04788 0.02292 -0.0502 0.02959 0.99048 -0.01706 -0.00923 0.01508 0.75168",
        "ExifTool:Warning" => "Error reading RIFF file (corrupted?)",
        "Vips:Error" => "libvips error",
      }, file.metadata.to_h)
    end
  end

  context "#in_memory_size" do
    should "be the size of the decoded image" do
      file = MediaFile.open("test/files/webp/test.webp")
      assert_equal(file.width * file.height * 3, file.in_memory_size)
    end
  end

  context "a WebP over the max WebP resolution" do
    should "not be decoded or treated as corrupt" do
      stub_const(MediaAsset, :MAX_WEBP_RESOLUTION, 1_000) do
        file = MediaFile.open("test/files/webp/test.webp")

        assert_equal(false, file.is_corrupt?)
        assert_equal(file.md5, file.pixel_hash)
      end
    end
  end

  # Lossy WebPs have no checksums, so garbage in a lossy bitstream usually decodes to a garbled image without an error.
  context "a WebP with a valid RIFF container" do
    should "be corrupt if its lossless bitstream is corrupt" do
      webp = File.binread("test/files/webp/lossless1.webp")
      webp[webp.bytesize / 2, 64] = "\xFF".b * 64

      with_media_file(webp) do |file|
        assert_equal(1000, file.width)
        assert_equal(307, file.height)
        assert_equal(15_368, file.file_size)
        assert_equal(:webp, file.file_ext)
        assert_equal("image/webp", file.mime_type)
        assert_equal("43944f367840a3210a17bd089fce19d5", file.md5)
        assert_equal("43944f367840a3210a17bd089fce19d5", file.pixel_hash)
        assert_equal(true, file.is_corrupt?)
        assert_equal(true, file.is_supported?)
        assert_equal(false, file.is_animated?)
        assert_nil(file.duration)
        assert_nil(file.frame_count)
        assert_nil(file.frame_rate)
        assert_equal({
          "File:FileType" => "WEBP (lossless)",
          "RIFF:ImageWidth" => 1000,
          "RIFF:ImageHeight" => 307,
          "RIFF:AlphaIsUsed" => "Yes",
          "Vips:Error" => "libvips error",
        }, file.metadata.to_h)
      end
    end

    should "be corrupt if its lossy bitstream is cut off" do
      webp = File.binread("test/files/webp/test.webp")
      webp = webp[0, webp.bytesize / 2]
      webp[4, 4] = [webp.bytesize - 8].pack("V")
      vp8 = webp.index("VP8 ")
      webp[vp8 + 4, 4] = [webp.bytesize - vp8 - 8].pack("V")

      with_media_file(webp) do |file|
        assert_equal(128, file.width)
        assert_equal(128, file.height)
        assert_equal(2464, file.file_size)
        assert_equal(:webp, file.file_ext)
        assert_equal("image/webp", file.mime_type)
        assert_equal("03081510c3f0491ced21f838419378ce", file.md5)
        assert_equal("03081510c3f0491ced21f838419378ce", file.pixel_hash)
        assert_equal(true, file.is_corrupt?)
        assert_equal(true, file.is_supported?)
        assert_equal(false, file.is_animated?)
        assert_nil(file.duration)
        assert_nil(file.frame_count)
        assert_nil(file.frame_rate)
        assert_equal({
          "File:FileType" => "WEBP",
          "RIFF:VP8Version" => "0 (bicubic reconstruction, normal loop)",
          "RIFF:ImageWidth" => 128,
          "RIFF:HorizontalScale" => 0,
          "RIFF:ImageHeight" => 128,
          "RIFF:VerticalScale" => 0,
          "Vips:Error" => "libvips error",
        }, file.metadata.to_h)
      end
    end
  end

  context "a WebP with other data after the end of the RIFF container" do
    should "have the same pixel hash as without it" do
      with_media_file(File.binread("test/files/webp/test.webp") + File.binread("test/files/archive/directory.zip")) do |file|
        assert_equal(128, file.width)
        assert_equal(128, file.height)
        assert_equal(5426, file.file_size)
        assert_equal(:webp, file.file_ext)
        assert_equal("image/webp", file.mime_type)
        assert_equal("b256934e022501632299fb23244b04b3", file.md5)
        assert_equal("3d9213ea387706db93f0b39247d77573", file.pixel_hash)
        assert_equal(false, file.is_corrupt?)
        assert_equal(true, file.is_supported?)
        assert_equal(false, file.is_animated?)
        assert_nil(file.duration)
        assert_nil(file.frame_count)
        assert_nil(file.frame_rate)
        assert_equal({
          "File:FileType" => "WEBP",
          "RIFF:VP8Version" => "0 (bicubic reconstruction, normal loop)",
          "RIFF:ImageWidth" => 128,
          "RIFF:HorizontalScale" => 0,
          "RIFF:ImageHeight" => 128,
          "RIFF:VerticalScale" => 0,
          "ExifTool:Warning" => "Error reading RIFF file (corrupted?)",
        }, file.metadata.to_h)
      end
    end
  end
end
