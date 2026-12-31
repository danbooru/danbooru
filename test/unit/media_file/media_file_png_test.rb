require "test_helper"
require "vips"

class MediaFilePngTest < ActiveSupport::TestCase
  context "Pixel hashes" do
    should "stay the same" do
      should_have_pixel_hashes(
        "png",
        "test/files/png/alpha.png" => "5daef1f4d42b97cc5cda14f93867b085",
        "test/files/png/empty.png" => "d41d8cd98f00b204e9800998ecf8427e",
        "test/files/png/jpg.png" => "acf4c4064d6e19ac268d4610051b78fc",
        "test/files/png/test-16bit-alpha.png" => "cef78699a5ff9fc9b7eeed8872bc76b3",
        "test/files/png/test-16bit-p3-profile.png" => "64c0e8538389564d1e8d4e33035287bc",
        "test/files/png/test-16bit-transparent.png" => "5e57e0e8fc8276f6dd820bfa81ddb2e3",
        "test/files/png/test-16bit.png" => "bc2582992afba42caec33539188f6dc2",
        "test/files/png/test-1x30000.png" => "9137af0d734ea40a81192c45d9fb083c",
        "test/files/png/test-6000x4000.png" => "9b5c168fd91cb44effa9613d62883748",
        "test/files/png/test-corrupt.png" => "45be9407698ec596ae981ce82488deb1",
        # XXX: the gAMA chunk is ignored. See the #2870 test below.
        "test/files/png/test-gamma-1.8.png" => :known_bug,
        "test/files/png/test-grey-16bit-transparent.png" => "5e57e0e8fc8276f6dd820bfa81ddb2e3",
        "test/files/png/test-grey-16bit.png" => "1d7a0d24adabbf7c73b795a70620c089",
        "test/files/png/test-grey-alpha.png" => "9cb5d4332b319f2ed9ea864730cd3207",
        "test/files/png/test-grey-profile.png" => "a48d1fc6cb252d74c31e9177e0b1349e",
        "test/files/png/test-interlaced-16bit.png" => "ee7c665158dd66584c9dadf1ca910f00",
        "test/files/png/test-interlaced.png" => "ee7c665158dd66584c9dadf1ca910f00",
        "test/files/png/test-numeric-description.png" => "2b2a07f6e61c9f59af7cdc36feb24a94",
        "test/files/png/test-offset-canvas.png" => "350c787e77c3bd294632076d238cf926",
        "test/files/png/test-p3-profile.png" => "e14ba019e86b2f8244af7c3841ded411",
        "test/files/png/test-palette-4bit.png" => "43b475b29e9c48dc102c03ac1217b6e7",
        "test/files/png/test-rotation-bad-chunk.png" => "723bce01fcc6b8444ae362467e8628af",
        "test/files/png/test-rotation-good-chunk.png" => "74a09fe28c95001f3ddd251a9fbb5d3a",
        "test/files/png/test-smpte-st-2084-profile.png" => "2414f820b2ec4d91867c10e1a59d493b",
        "test/files/png/test-truncated.png" => "5e8724d331693a2e6508666c0bcc6e1b",
        "test/files/png/test-wide-gamut-profile.png" => "9705fa306571074dc89fdd96d9814435",
        "test/files/png/test.png" => "d351db38efb2697d355cf89853099539",
      )
    end
  end

  context "Previews" do
    should "be generated properly" do
      should_generate_previews(
        "png",
        "test/files/png/alpha.png" => [85, 62, "97ffccd02f20bde66e9619bf9ac488d8"],
        "test/files/png/empty.png" => nil,
        "test/files/png/jpg.png" => [16, 16, "3e965ef667d55e36e999828781cae4dd"],
        "test/files/png/test-16bit-alpha.png" => [64, 48, "b5a78ecc7a61dd6e798d69edb87d6f39"],
        "test/files/png/test-16bit-p3-profile.png" => [64, 48, "7a090b0fc35ab3951fe749955319bd4d"],
        "test/files/png/test-16bit-transparent.png" => [64, 48, "455f138cb51e0b0debc672ed9477d204"],
        "test/files/png/test-16bit.png" => [64, 48, "77b05ac6735d03d91cba881ef9650111"],
        "test/files/png/test-1x30000.png" => [1, 150, "956fc7ded3f455bbad41bb1e28edb870"],
        "test/files/png/test-6000x4000.png" => [150, 100, "3f2de228a99bd5652dcedfa32a1bb09c"],
        "test/files/png/test-corrupt.png" => nil,
        # XXX: the gAMA chunk is ignored. See the #2870 test below.
        "test/files/png/test-gamma-1.8.png" => :known_bug,
        "test/files/png/test-grey-16bit-transparent.png" => [64, 48, "455f138cb51e0b0debc672ed9477d204"],
        "test/files/png/test-grey-16bit.png" => [64, 48, "7ce57fce16ce521358433bfd102381b9"],
        "test/files/png/test-grey-alpha.png" => [64, 48, "b8bad2445423e8669c99917c9952d18e"],
        "test/files/png/test-grey-profile.png" => [64, 48, "00d3cb02185cec09ea8c8c12d668e931"],
        "test/files/png/test-interlaced-16bit.png" => [64, 32, "ee7c665158dd66584c9dadf1ca910f00"],
        "test/files/png/test-interlaced.png" => [64, 32, "ee7c665158dd66584c9dadf1ca910f00"],
        "test/files/png/test-numeric-description.png" => [1, 1, "2b2a07f6e61c9f59af7cdc36feb24a94"],
        "test/files/png/test-offset-canvas.png" => [64, 48, "77b05ac6735d03d91cba881ef9650111"],
        "test/files/png/test-p3-profile.png" => [64, 48, "1f37432e8aaabfe2d706298e676e4001"],
        "test/files/png/test-palette-4bit.png" => [64, 85, "629a439a9117f70ae66bfc956ed70004"],
        "test/files/png/test-rotation-bad-chunk.png" => [128, 96, "f0c3b707b69c92c5f27bf0b4f8100aad"],
        "test/files/png/test-rotation-good-chunk.png" => [64, 128, "8aea457981c3bac825b50cf64b787398"],
        "test/files/png/test-truncated.png" => [150, 150, "35613c2e95624be33073b0afda16e252"],
        "test/files/png/test-wide-gamut-profile.png" => [64, 48, "fa59897bb249b05485379eb0b0847a28"],
        "test/files/png/test-smpte-st-2084-profile.png" => :known_bug,
        "test/files/png/test.png" => [113, 150, "1601c102d365a1de190daec46301aeeb"],
      )
    end

    should "be generated properly as WebP" do
      should_generate_previews(
        "png",
        format: :webp,
        "test/files/png/alpha.png" => [85, 62, "e3ce426e125ec18c7d07549822cdeb05"],
        "test/files/png/empty.png" => nil,
        "test/files/png/jpg.png" => [16, 16, "312a3f84f99671466b6510a9e68c6dc0"],
        "test/files/png/test-16bit-alpha.png" => [64, 48, "de72049570818a049d6977dd22a662ac"],
        "test/files/png/test-16bit-p3-profile.png" => [64, 48, "7170ae4b3bdb42ad3ab8f44757a66c67"],
        "test/files/png/test-16bit-transparent.png" => [64, 48, "455f138cb51e0b0debc672ed9477d204"],
        "test/files/png/test-16bit.png" => [64, 48, "78fcdd299a005ff19eb140e7fb629e60"],
        "test/files/png/test-1x30000.png" => [1, 720, "41ceb34227555b259f50c180c0e1ff01"],
        "test/files/png/test-6000x4000.png" => [720, 480, "60f8a85a778f16a05c5f5516cccf7a84"],
        "test/files/png/test-corrupt.png" => nil,
        # XXX: the gAMA chunk is ignored. See the #2870 test below.
        "test/files/png/test-gamma-1.8.png" => :known_bug,
        "test/files/png/test-grey-16bit-transparent.png" => [64, 48, "455f138cb51e0b0debc672ed9477d204"],
        "test/files/png/test-grey-16bit.png" => [64, 48, "a0a3f8f7a4af8aaf004a83be425c1413"],
        "test/files/png/test-grey-alpha.png" => [64, 48, "4321d9363b5c8d08be1d7a6f8e3556be"],
        "test/files/png/test-grey-profile.png" => [64, 48, "b82b073785b32b24da0f3664d7672de7"],
        "test/files/png/test-interlaced-16bit.png" => [64, 32, "ee7c665158dd66584c9dadf1ca910f00"],
        "test/files/png/test-interlaced.png" => [64, 32, "ee7c665158dd66584c9dadf1ca910f00"],
        "test/files/png/test-numeric-description.png" => [1, 1, "2b2a07f6e61c9f59af7cdc36feb24a94"],
        "test/files/png/test-offset-canvas.png" => [64, 48, "78fcdd299a005ff19eb140e7fb629e60"],
        "test/files/png/test-p3-profile.png" => [64, 48, "5d62731be89a9b955c3e052a049e6c28"],
        "test/files/png/test-palette-4bit.png" => [64, 85, "cd211e8ee2e8d5052063ecfa0a56523e"],
        "test/files/png/test-rotation-bad-chunk.png" => [128, 96, "22af908360d7c1de4b718ec08f171d4d"],
        "test/files/png/test-rotation-good-chunk.png" => [64, 128, "13a80598169691c44211a5ee8585158c"],
        "test/files/png/test-smpte-st-2084-profile.png" => :known_bug,
        "test/files/png/test-truncated.png" => [512, 512, "9b3a0627913259128ccb0dc8a6eb019f"],
        "test/files/png/test-wide-gamut-profile.png" => [64, 48, "0ca8dfbd7b76c4707fa865ac720494cd"],
        "test/files/png/test.png" => [540, 720, "04cc6060af7f88fbd8827343df83d80c"],
      )
    end

    should "have a white background for transparent 16-bit color and greyscale PNGs" do
      color = MediaFile.open("test/files/png/test-16bit-transparent.png").preview!(50, 50)
      assert_equal(255, Vips::Image.new_from_file(color.path).min)

      grey = MediaFile.open("test/files/png/test-grey-16bit-transparent.png").preview!(50, 50)
      assert_equal(255, Vips::Image.new_from_file(grey.path).min)
    end
  end

  context "Generated PNGs" do
    should "have the right pixel hashes" do
      assert_generated_pixel_hash("dc1c845d8b8c3b818eba1078cc9ed294", "png", "grey")
      assert_generated_pixel_hash("dc1c845d8b8c3b818eba1078cc9ed294", "png", "grey", bitdepth: 16)
      assert_generated_pixel_hash("f6dfb698f425fb40d6e6a38720fa3e44", "png", "grey", bitdepth: 1)
      assert_generated_pixel_hash("4ba55474ed59981247336a18bed7c71c", "png", "grey", bitdepth: 2)
      assert_generated_pixel_hash("f7d73fe323d30a8e03b78ede7558f539", "png", "grey", bitdepth: 4)
      assert_generated_pixel_hash("4db5870983ad75287bb897ce0faebf68", "png", "grey-alpha")
      assert_generated_pixel_hash("4db5870983ad75287bb897ce0faebf68", "png", "grey-alpha", bitdepth: 16)
      assert_generated_pixel_hash("ef1460124f17f5228497c6393d0a55bc", "png", "rgb", bitdepth: 16)
      assert_generated_pixel_hash("426c0801915416ffce6b6e855b629259", "png", "rgba")
      assert_generated_pixel_hash("426c0801915416ffce6b6e855b629259", "png", "rgba", bitdepth: 16)

      # Big images test that the whole image is hashed, and that libvips can hold interlaced and rotated images in memory.
      assert_generated_pixel_hash("9e0640d4ad35e114c563fbbb505e019f", "png", "rgb", size: [6000, 4000])
      assert_generated_pixel_hash("141c67a80ab59a0c1ed094363be4a908", "png", "rgba", size: [6000, 4000], bitdepth: 16, interlace: true)
      assert_generated_pixel_hash("8c5a2c77f057a3e748b720a60125f9c9", "png", "rotated", size: [6000, 4000])

      # Interlaced PNGs are deinterlaced the same way for every color type, so they're only tested with the biggest kind.
      # assert_generated_pixel_hash("dc1c845d8b8c3b818eba1078cc9ed294", "png", "grey", interlace: true)
      # assert_generated_pixel_hash("dc1c845d8b8c3b818eba1078cc9ed294", "png", "grey", bitdepth: 16, interlace: true)
      # assert_generated_pixel_hash("4db5870983ad75287bb897ce0faebf68", "png", "grey-alpha", interlace: true)
      # assert_generated_pixel_hash("4db5870983ad75287bb897ce0faebf68", "png", "grey-alpha", bitdepth: 16, interlace: true)
      # assert_generated_pixel_hash("ef1460124f17f5228497c6393d0a55bc", "png", "rgb", interlace: true)
      # assert_generated_pixel_hash("ef1460124f17f5228497c6393d0a55bc", "png", "rgb", bitdepth: 16, interlace: true)
      # assert_generated_pixel_hash("426c0801915416ffce6b6e855b629259", "png", "rgba", interlace: true)

      # Compressed PNGs are tested by test/files/png/test-6000x4000.png.
      # assert_generated_pixel_hash("ef1460124f17f5228497c6393d0a55bc", "png", "rgb", compression: 6)
    end
  end

  context "a normal PNG file" do
    should "be parsed correctly" do
      file = MediaFile.open("test/files/png/test.png")

      assert_equal(768, file.width)
      assert_equal(1024, file.height)
      assert_equal(446_148, file.file_size)
      assert_equal(:png, file.file_ext)
      assert_equal("image/png", file.mime_type)
      assert_equal("081a5c3b92d8980d1aadbd215bfac5b9", file.md5)
      assert_equal("d351db38efb2697d355cf89853099539", file.pixel_hash)
      assert_equal(false, file.is_corrupt?)
      assert_equal(true, file.is_supported?)
      assert_equal(false, file.is_animated?)
      assert_nil(file.duration)
      assert_equal(1, file.frame_count)
      assert_nil(file.frame_rate)
      assert_equal({
        "File:FileType" => "PNG",
        "PNG:ImageWidth" => 768,
        "PNG:ImageHeight" => 1024,
        "PNG:BitDepth" => 8,
        "PNG:ColorType" => "RGB",
        "PNG:Compression" => "Deflate/Inflate",
        "PNG:Filter" => "Adaptive",
        "PNG:Interlace" => "Noninterlaced",
        "PNG:VirtualImageWidth" => 768,
        "PNG:VirtualImageHeight" => 1024,
        "PNG:VirtualPageUnits" => 0,
        "PNG-pHYs:PixelsPerUnitX" => 2834,
        "PNG-pHYs:PixelsPerUnitY" => 2834,
        "PNG-pHYs:PixelUnits" => "meters",
      }, file.metadata.to_h)
    end
  end

  context "a PNG with an alpha channel" do
    should "be parsed correctly" do
      file = MediaFile.open("test/files/png/alpha.png")

      assert_equal(85, file.width)
      assert_equal(62, file.height)
      assert_equal(1136, file.file_size)
      assert_equal(:png, file.file_ext)
      assert_equal("image/png", file.mime_type)
      assert_equal("200be2be97a465ecd2054a51522f65b5", file.md5)
      assert_equal("5daef1f4d42b97cc5cda14f93867b085", file.pixel_hash)
      assert_equal(false, file.is_corrupt?)
      assert_equal(true, file.is_supported?)
      assert_equal(false, file.is_animated?)
      assert_nil(file.duration)
      assert_equal(1, file.frame_count)
      assert_nil(file.frame_rate)
      assert_equal({
        "File:FileType" => "PNG",
        "PNG:ImageWidth" => 85,
        "PNG:ImageHeight" => 62,
        "PNG:BitDepth" => 8,
        "PNG:ColorType" => "Palette",
        "PNG:Compression" => "Deflate/Inflate",
        "PNG:Filter" => "Adaptive",
        "PNG:Interlace" => "Noninterlaced",
      }, file.metadata.to_h)
    end
  end

  context "a corrupt PNG" do
    should "be parsed correctly" do
      file = MediaFile.open("test/files/png/test-corrupt.png")

      assert_equal(32, file.width)
      assert_equal(32, file.height)
      assert_equal(61, file.file_size)
      assert_equal(:png, file.file_ext)
      assert_equal("image/png", file.mime_type)
      assert_equal("45be9407698ec596ae981ce82488deb1", file.md5)
      assert_equal("45be9407698ec596ae981ce82488deb1", file.pixel_hash)
      assert_equal(true, file.is_corrupt?)
      assert_equal(true, file.is_supported?)
      assert_equal(false, file.is_animated?)
      assert_nil(file.duration)
      assert_equal(1, file.frame_count)
      assert_nil(file.frame_rate)
      assert_equal({
        "File:FileType" => "PNG",
        "PNG:ImageWidth" => 32,
        "PNG:ImageHeight" => 32,
        "PNG:BitDepth" => 1,
        "PNG:ColorType" => "Grayscale",
        "PNG:Compression" => "Deflate/Inflate",
        "PNG:Filter" => "Adaptive",
        "PNG:Interlace" => "Noninterlaced",
        "PNG:Gamma" => 1,
        "Vips:Error" => "libvips error",
      }, file.metadata.to_h)
    end
  end

  context "a PNG that's cut off partway through its pixels" do
    should "be parsed correctly" do
      # libvips fails after it's written part of the pixels for `pixel_hash`.
      file = MediaFile.open("test/files/png/test-truncated.png")

      assert_equal(512, file.width)
      assert_equal(512, file.height)
      assert_equal(1286, file.file_size)
      assert_equal(:png, file.file_ext)
      assert_equal("image/png", file.mime_type)
      assert_equal("5e8724d331693a2e6508666c0bcc6e1b", file.md5)
      assert_equal("5e8724d331693a2e6508666c0bcc6e1b", file.pixel_hash)
      assert_equal(true, file.is_corrupt?)
      assert_equal(true, file.is_supported?)
      assert_equal(false, file.is_animated?)
      assert_nil(file.duration)
      assert_equal(1, file.frame_count)
      assert_nil(file.frame_rate)
      assert_equal({
        "File:FileType" => "PNG",
        "PNG:ImageWidth" => 512,
        "PNG:ImageHeight" => 512,
        "PNG:BitDepth" => 8,
        "PNG:ColorType" => "Grayscale",
        "PNG:Compression" => "Deflate/Inflate",
        "PNG:Filter" => "Adaptive",
        "PNG:Interlace" => "Noninterlaced",
        "PNG-pHYs:PixelsPerUnitX" => 1000,
        "PNG-pHYs:PixelsPerUnitY" => 1000,
        "PNG-pHYs:PixelUnits" => "meters",
        "ExifTool:Warning" => "Truncated PNG image",
        "Vips:Error" => "libvips error",
      }, file.metadata.to_h)
    end
  end

  context "a PNG with a non-standard EXIF orientation flag" do
    should "be parsed correctly" do
      file = MediaFile.open("test/files/png/test-rotation-bad-chunk.png")

      assert_equal(128, file.width)
      assert_equal(96, file.height)
      assert_equal(27_176, file.file_size)
      assert_equal(:png, file.file_ext)
      assert_equal("image/png", file.mime_type)
      assert_equal("469dae61c1642a527009dc387fb38629", file.md5)
      assert_equal("723bce01fcc6b8444ae362467e8628af", file.pixel_hash)
      assert_equal(false, file.is_corrupt?)
      assert_equal(true, file.is_supported?)
      assert_equal(false, file.is_animated?)
      assert_nil(file.duration)
      assert_equal(1, file.frame_count)
      assert_nil(file.frame_rate)
      assert_equal({
        "File:FileType" => "PNG",
        "File:ExifByteOrder" => "Little-endian (Intel, II)",
        "PNG:ImageWidth" => 128,
        "PNG:ImageHeight" => 96,
        "PNG:BitDepth" => 8,
        "PNG:ColorType" => "RGB",
        "PNG:Compression" => "Deflate/Inflate",
        "PNG:Filter" => "Adaptive",
        "PNG:Interlace" => "Noninterlaced",
        "PNG:Gamma" => 2.2,
        "PNG:WhitePointX" => 0.3127,
        "PNG:WhitePointY" => 0.329,
        "PNG:RedX" => 0.64,
        "PNG:RedY" => 0.33,
        "PNG:GreenX" => 0.3,
        "PNG:GreenY" => 0.6,
        "PNG:BlueX" => 0.15,
        "PNG:BlueY" => 0.06,
        "PNG:BackgroundColor" => "255 255 255",
        "PNG:Datecreate" => "2021-09-22T20:48:24-05:00",
        "PNG:Datemodify" => "2021-09-21T11:17:35-05:00",
        "PNG:ExifColorSpace" => 65_535,
        "PNG:ExifExifOffset" => 90,
        "PNG:ExifExifVersion" => "48, 50, 49, 48",
        "PNG:ExifFlashPixVersion" => "48, 49, 48, 48",
        "PNG:ExifPixelXDimension" => 128,
        "PNG:ExifPixelYDimension" => 96,
        "PNG-pHYs:PixelsPerUnitX" => 11_811,
        "PNG-pHYs:PixelsPerUnitY" => 11_811,
        "PNG-pHYs:PixelUnits" => "meters",
        "ExifTool:Warning" => "[minor] Text/EXIF chunk(s) found after PNG IDAT (may be ignored by some readers) [x9]",
        "IFD0:Orientation" => "Rotate 90 CW",
        "IFD0:XResolution" => 300,
        "IFD0:YResolution" => 300,
        "IFD0:ResolutionUnit" => "inches",
        "ExifIFD:ExifVersion" => "0210",
        "ExifIFD:FlashpixVersion" => "0100",
        "ExifIFD:ColorSpace" => "Uncalibrated",
        "ExifIFD:ExifImageWidth" => 128,
        "ExifIFD:ExifImageHeight" => 96,
      }, file.metadata.to_h)
    end
  end

  context "a PNG with a standard EXIF orientation flag" do
    should "be parsed correctly, with the width and height swapped to match the rotation" do
      file = MediaFile.open("test/files/png/test-rotation-good-chunk.png")

      assert_equal(64, file.width)
      assert_equal(128, file.height)
      assert_equal(21_557, file.file_size)
      assert_equal(:png, file.file_ext)
      assert_equal("image/png", file.mime_type)
      assert_equal("af7c636bf780b300a9070ed51accf80e", file.md5)
      assert_equal("74a09fe28c95001f3ddd251a9fbb5d3a", file.pixel_hash)
      assert_equal(false, file.is_corrupt?)
      assert_equal(true, file.is_supported?)
      assert_equal(false, file.is_animated?)
      assert_nil(file.duration)
      assert_equal(1, file.frame_count)
      assert_nil(file.frame_rate)
      assert_equal({
        "File:FileType" => "PNG",
        "File:ExifByteOrder" => "Little-endian (Intel, II)",
        "PNG:ImageWidth" => 128,
        "PNG:ImageHeight" => 64,
        "PNG:BitDepth" => 8,
        "PNG:ColorType" => "RGB",
        "PNG:Compression" => "Deflate/Inflate",
        "PNG:Filter" => "Adaptive",
        "PNG:Interlace" => "Noninterlaced",
        "IFD0:Orientation" => "Rotate 90 CW",
        "IFD0:XResolution" => 144,
        "IFD0:YResolution" => 144,
        "IFD0:ResolutionUnit" => "inches",
        "IFD0:YCbCrPositioning" => "Centered",
        "ExifIFD:ExifVersion" => "0210",
        "ExifIFD:ComponentsConfiguration" => "Y, Cb, Cr, -",
        "ExifIFD:UserComment" => "Sc",
        "ExifIFD:FlashpixVersion" => "0100",
        "ExifIFD:ColorSpace" => "sRGB",
        "ExifIFD:ExifImageWidth" => 128,
        "ExifIFD:ExifImageHeight" => 64,
        "PNG-pHYs:PixelsPerUnitX" => 1000,
        "PNG-pHYs:PixelsPerUnitY" => 1000,
        "PNG-pHYs:PixelUnits" => "meters",
      }, file.metadata.to_h)
    end
  end

  context "an interlaced PNG" do
    should "be parsed correctly" do
      file = MediaFile.open("test/files/png/test-interlaced.png")

      assert_equal(64, file.width)
      assert_equal(32, file.height)
      assert_equal(142, file.file_size)
      assert_equal(:png, file.file_ext)
      assert_equal("image/png", file.mime_type)
      assert_equal("aac7c156e64d03bc7476c3a601d9b7ad", file.md5)
      assert_equal("ee7c665158dd66584c9dadf1ca910f00", file.pixel_hash)
      assert_equal(false, file.is_corrupt?)
      assert_equal(true, file.is_supported?)
      assert_equal(false, file.is_animated?)
      assert_nil(file.duration)
      assert_equal(1, file.frame_count)
      assert_nil(file.frame_rate)
      assert_equal({
        "File:FileType" => "PNG",
        "PNG:ImageWidth" => 64,
        "PNG:ImageHeight" => 32,
        "PNG:BitDepth" => 8,
        "PNG:ColorType" => "RGB",
        "PNG:Compression" => "Deflate/Inflate",
        "PNG:Filter" => "Adaptive",
        "PNG:Interlace" => "Adam7 Interlace",
        "PNG-pHYs:PixelsPerUnitX" => 2834,
        "PNG-pHYs:PixelsPerUnitY" => 2834,
        "PNG-pHYs:PixelUnits" => "meters",
      }, file.metadata.to_h)
    end
  end

  context "an interlaced 16-bit PNG" do
    should "be parsed correctly" do
      file = MediaFile.open("test/files/png/test-interlaced-16bit.png")

      assert_equal(64, file.width)
      assert_equal(32, file.height)
      assert_equal(179, file.file_size)
      assert_equal(:png, file.file_ext)
      assert_equal("image/png", file.mime_type)
      assert_equal("6f3284ae6e2a5db799e30de446bc47da", file.md5)
      assert_equal("ee7c665158dd66584c9dadf1ca910f00", file.pixel_hash)
      assert_equal(false, file.is_corrupt?)
      assert_equal(true, file.is_supported?)
      assert_equal(false, file.is_animated?)
      assert_nil(file.duration)
      assert_equal(1, file.frame_count)
      assert_nil(file.frame_rate)
      assert_equal({
        "File:FileType" => "PNG",
        "PNG:ImageWidth" => 64,
        "PNG:ImageHeight" => 32,
        "PNG:BitDepth" => 16,
        "PNG:ColorType" => "RGB",
        "PNG:Compression" => "Deflate/Inflate",
        "PNG:Filter" => "Adaptive",
        "PNG:Interlace" => "Adam7 Interlace",
        "PNG-pHYs:PixelsPerUnitX" => 2834,
        "PNG-pHYs:PixelsPerUnitY" => 2834,
        "PNG-pHYs:PixelUnits" => "meters",
      }, file.metadata.to_h)
    end
  end

  context "a very tall PNG" do
    should "be parsed correctly" do
      file = MediaFile.open("test/files/png/test-1x30000.png")

      assert_equal(1, file.width)
      assert_equal(30_000, file.height)
      assert_equal(625, file.file_size)
      assert_equal(:png, file.file_ext)
      assert_equal("image/png", file.mime_type)
      assert_equal("b25da801df66e7944f782a9ba6ecb559", file.md5)
      assert_equal("9137af0d734ea40a81192c45d9fb083c", file.pixel_hash)
      assert_equal(false, file.is_corrupt?)
      assert_equal(true, file.is_supported?)
      assert_equal(false, file.is_animated?)
      assert_nil(file.duration)
      assert_equal(1, file.frame_count)
      assert_nil(file.frame_rate)
      assert_equal({
        "File:FileType" => "PNG",
        "PNG:ImageWidth" => 1,
        "PNG:ImageHeight" => 30_000,
        "PNG:BitDepth" => 8,
        "PNG:ColorType" => "Grayscale",
        "PNG:Compression" => "Deflate/Inflate",
        "PNG:Filter" => "Adaptive",
        "PNG:Interlace" => "Noninterlaced",
        "PNG-pHYs:PixelsPerUnitX" => 1000,
        "PNG-pHYs:PixelsPerUnitY" => 1000,
        "PNG-pHYs:PixelUnits" => "meters",
      }, file.metadata.to_h)
    end
  end

  context "a PNG with a gAMA chunk" do
    should_when_fixed "apply the PNG gamma (#2870)" do
      file_name = "test/files/png/test-gamma-1.8.png"

      # The same as test-offset-canvas.png, because the gamma isn't applied.
      assert_not_equal(
        ["350c787e77c3bd294632076d238cf926", [64, 48, "77b05ac6735d03d91cba881ef9650111"], [64, 48, "78fcdd299a005ff19eb140e7fb629e60"]],
        [MediaFile.open(file_name, &:pixel_hash), preview_summary(file_name, format: :jpeg), preview_summary(file_name, format: :webp)],
      )
    end

    should "be parsed correctly" do
      file = MediaFile.open("test/files/png/test-gamma-1.8.png")

      assert_equal(64, file.width)
      assert_equal(48, file.height)
      assert_equal(1958, file.file_size)
      assert_equal(:png, file.file_ext)
      assert_equal("image/png", file.mime_type)
      assert_equal("96d2bb2328a39df37b498594ef961fda", file.md5)
      assert_equal(false, file.is_corrupt?)
      assert_equal(true, file.is_supported?)
      assert_equal(false, file.is_animated?)
      assert_nil(file.duration)
      assert_equal(1, file.frame_count)
      assert_nil(file.frame_rate)
      assert_equal({
        "File:FileType" => "PNG",
        "PNG:ImageWidth" => 64,
        "PNG:ImageHeight" => 48,
        "PNG:BitDepth" => 8,
        "PNG:ColorType" => "RGB",
        "PNG:Compression" => "Deflate/Inflate",
        "PNG:Filter" => "Adaptive",
        "PNG:Interlace" => "Noninterlaced",
        "PNG:Gamma" => 1.8,
        "PNG:WhitePointX" => 0.3127,
        "PNG:WhitePointY" => 0.329,
        "PNG:RedX" => 0.64,
        "PNG:RedY" => 0.33,
        "PNG:GreenX" => 0.3,
        "PNG:GreenY" => 0.6,
        "PNG:BlueX" => 0.15,
        "PNG:BlueY" => 0.06,
        "PNG-pHYs:PixelsPerUnitX" => 1000,
        "PNG-pHYs:PixelsPerUnitY" => 1000,
        "PNG-pHYs:PixelUnits" => "meters",
      }, file.metadata.to_h)
    end
  end

  context "an empty file with a .png extension" do
    should "be parsed correctly" do
      file = MediaFile.open("test/files/png/empty.png")

      assert_equal(0, file.width)
      assert_equal(0, file.height)
      assert_equal(0, file.file_size)
      assert_equal(:bin, file.file_ext)
      assert_equal("application/octet-stream", file.mime_type)
      assert_equal("d41d8cd98f00b204e9800998ecf8427e", file.md5)
      assert_equal("d41d8cd98f00b204e9800998ecf8427e", file.pixel_hash)
      assert_equal(false, file.is_corrupt?)
      assert_equal(true, file.is_supported?)
      assert_equal(false, file.is_animated?)
      assert_nil(file.duration)
      assert_nil(file.frame_count)
      assert_nil(file.frame_rate)
      assert_equal({
        "ExifTool:Error" => "File is empty",
      }, file.metadata.to_h)
    end
  end

  context "a JPEG file saved with a .png extension" do
    should "be parsed correctly" do
      file = MediaFile.open("test/files/png/jpg.png")

      assert_equal(16, file.width)
      assert_equal(16, file.height)
      assert_equal(989, file.file_size)
      assert_equal(:jpg, file.file_ext)
      assert_equal("image/jpeg", file.mime_type)
      assert_equal("474cf654bff1204d1041b8e92f93d7a4", file.md5)
      assert_equal("acf4c4064d6e19ac268d4610051b78fc", file.pixel_hash)
      assert_equal(false, file.is_corrupt?)
      assert_equal(true, file.is_supported?)
      assert_equal(false, file.is_animated?)
      assert_nil(file.duration)
      assert_nil(file.frame_count)
      assert_nil(file.frame_rate)
      assert_equal({
        "File:FileType" => "JPEG",
        "File:ExifByteOrder" => "Little-endian (Intel, II)",
        "File:ImageWidth" => 16,
        "File:ImageHeight" => 16,
        "File:EncodingProcess" => "Baseline DCT, Huffman coding",
        "File:BitsPerSample" => 8,
        "File:ColorComponents" => 3,
        "File:YCbCrSubSampling" => "YCbCr4:2:0 (2 2)",
        "JFIF:JFIFVersion" => 1.01,
        "JFIF:ResolutionUnit" => "inches",
        "JFIF:XResolution" => 96,
        "JFIF:YResolution" => 96,
        "IFD0:XResolution" => 96,
        "IFD0:YResolution" => 96,
        "IFD0:ResolutionUnit" => "inches",
        "IFD0:Software" => "Paint.NET v3.5.11",
        "IFD0:Exif_0x0301" => 2.199978,
      }, file.metadata.to_h)
    end
  end

  context "a PNG with a SMPTE ST 2084 (PQ) color profile" do
    should_when_fixed "generate a thumbnail with the right colors (#6604)" do
      file_name = "test/files/png/test-smpte-st-2084-profile.png"

      # The thumbnail is washed out, because libvips can't convert PQ to sRGB.
      assert_not_equal(
        [[150, 150, "aae0d2490ff350bf7965e0bcf98959e2"], [500, 500, "c94dc8fbdddc8f378a9fae838e6ac49a"]],
        [preview_summary(file_name, format: :jpeg), preview_summary(file_name, format: :webp)],
      )
    end

    should "be parsed correctly" do
      file = MediaFile.open("test/files/png/test-smpte-st-2084-profile.png")

      assert_equal(500, file.width)
      assert_equal(500, file.height)
      assert_equal(7564, file.file_size)
      assert_equal(:png, file.file_ext)
      assert_equal("image/png", file.mime_type)
      assert_equal("6ed0112a3660aabfade57b1a1e09a1dd", file.md5)
      assert_equal("2414f820b2ec4d91867c10e1a59d493b", file.pixel_hash)
      assert_equal(false, file.is_corrupt?)
      assert_equal(true, file.is_supported?)
      assert_equal(false, file.is_animated?)
      assert_nil(file.duration)
      assert_equal(1, file.frame_count)
      assert_nil(file.frame_rate)
      assert_equal({
        "File:FileType" => "PNG",
        "PNG:ImageWidth" => 500,
        "PNG:ImageHeight" => 500,
        "PNG:BitDepth" => 8,
        "PNG:ColorType" => "RGB",
        "PNG:Compression" => "Deflate/Inflate",
        "PNG:Filter" => "Adaptive",
        "PNG:Interlace" => "Adam7 Interlace",
        "PNG:ProfileName" => "ITUR_2100_PQ_FULL",
        "ICC-header:ProfileCMMType" => "Adobe Systems Inc.",
        "ICC-header:ProfileVersion" => "4.2.0",
        "ICC-header:ProfileClass" => "Display Device Profile",
        "ICC-header:ColorSpaceData" => "RGB ",
        "ICC-header:ProfileConnectionSpace" => "XYZ ",
        "ICC-header:ProfileDateTime" => "2015:08:25 21:16:58",
        "ICC-header:ProfileFileSignature" => "acsp",
        "ICC-header:PrimaryPlatform" => "Unknown ()",
        "ICC-header:CMMFlags" => "Not Embedded, Independent",
        "ICC-header:DeviceManufacturer" => "",
        "ICC-header:DeviceModel" => "",
        "ICC-header:DeviceAttributes" => "Reflective, Glossy, Positive, Color",
        "ICC-header:RenderingIntent" => "Media-Relative Colorimetric",
        "ICC-header:ConnectionSpaceIlluminant" => "0.9642 1 0.82491",
        "ICC-header:ProfileCreator" => "Adobe Systems Inc.",
        "ICC-header:ProfileID" => "eeac2efe66dc8a0fae5fea828f2c4ebc",
        "ICC_Profile:ProfileDescription" => "High Dynamic Range UHDTV Wide Color Gamut Display (Rec. 2020) - SMPTE ST 2084 PQ EOTF",
        "ICC_Profile:ProfileCopyright" => "Copyright 2015 Adobe Systems Incorporated",
        "ICC_Profile:MediaWhitePoint" => "0.9642 1 0.82491",
        "ICC_Profile:ChromaticAdaptation" => "1.0479 0.02292 -0.05022 0.02959 0.99048 -0.01707 -0.00925 0.01508 0.75168",
        "ICC_Profile:Technology" => "Video Monitor",
        "ICC_Profile:Luminance" => "0 100 0",
        "PNG-pHYs:PixelsPerUnitX" => 11_811,
        "PNG-pHYs:PixelsPerUnitY" => 11_811,
        "PNG-pHYs:PixelUnits" => "meters",
      }, file.metadata.to_h)
    end
  end

  def png_with_text_chunks(text_chunks)
    chunk = ->(type, data) { [data.bytesize].pack("N") + type + data + [Zlib.crc32(type + data)].pack("N") }

    png = "\x89PNG\r\n\x1a\n".b +
      chunk.call("IHDR", [1, 1, 8, 0, 0, 0, 0].pack("NNC5")) +
      text_chunks.map { |keyword, text| chunk.call("tEXt", "#{keyword}\0#{text}".b) }.join +
      chunk.call("IDAT", Zlib.deflate("\0\0")) +
      chunk.call("IEND", "")

    Tempfile.new(["metadata", ".png"]).tap { |file| File.binwrite(file.path, png) }
  end

  context "a PNG with too much metadata" do
    should "remove the largest values when the metadata is too large" do
      file = png_with_text_chunks("Comment" => "a" * 11.kilobytes, "Title" => "title")
      metadata = ExifTool.new(file).metadata(max_size: 10.kilobytes)

      assert_equal("[OVERSIZED]", metadata["PNG:Comment"])
      assert_equal("title", metadata["PNG:Title"])
      assert_equal(1, metadata["PNG:ImageWidth"])
      assert_operator(metadata.to_h.to_json.bytesize, :<=, 10.kilobytes)
    end

    should "remove the largest values when there are too many values" do
      file = png_with_text_chunks((1..300).to_h { |i| ["Keyword#{i}", "a" * (4.kilobytes + i)] }.merge("Title" => "title"))
      metadata = MediaFile.open(file).metadata

      assert_equal("[OVERSIZED]", metadata["PNG:Keyword300"])
      assert_equal("a" * (4.kilobytes + 1), metadata["PNG:Keyword1"])
      assert_equal("title", metadata["PNG:Title"])
      assert_operator(metadata.to_h.to_json.bytesize, :<=, 1.megabyte)
    end

    should "drop the largest keys when replacing the values isn't enough" do
      file = png_with_text_chunks((1..20_000).to_h { |i| [("k" * (60 + (i % 10))) + i.to_s, "a"] }.merge("Title" => "title"))
      metadata = MediaFile.open(file).metadata

      assert_equal(1, metadata["PNG:ImageWidth"])
      assert_equal("title", metadata["PNG:Title"])
      assert_operator(metadata.to_h.to_json.bytesize, :<=, 1.megabyte)
    end

    should "return an error when exiftool prints more than the output limit" do
      file = png_with_text_chunks("Comment" => "a" * 20.kilobytes)

      stub_const(ExternalCommand, :OUTPUT_LIMIT, 10.kilobytes) do
        metadata = MediaFile.open(file).metadata

        assert_equal({ "Danbooru:ExifToolError" => "exiftool printed more than 10240 bytes" }, metadata.to_h)
      end
    end

    should "not remove anything when the metadata isn't too large" do
      file = png_with_text_chunks("Comment" => "a" * 100.kilobytes)

      assert_equal("a" * 100.kilobytes, MediaFile.open(file).metadata["PNG:Comment"])
    end
  end

  context "#in_memory_size" do
    should "be 0 for PNGs that are decoded a few rows at a time" do
      assert_equal(0, MediaFile.open("test/files/png/test.png").in_memory_size)
      assert_equal(0, MediaFile.open("test/files/png/test-rotation-bad-chunk.png").in_memory_size)
    end

    should "be the size of the decoded image for rotated PNGs" do
      assert_equal(128 * 64 * 3, MediaFile.open("test/files/png/test-rotation-good-chunk.png").in_memory_size)
    end

    should "be the size of the decoded image for interlaced PNGs" do
      assert_equal(64 * 32 * 3, MediaFile.open("test/files/png/test-interlaced.png").in_memory_size)
      assert_equal(64 * 32 * 3 * 2, MediaFile.open("test/files/png/test-interlaced-16bit.png").in_memory_size)
    end
  end

  context "a PNG with a bad chunk CRC" do
    should "be corrupt if the chunk's data is wrong" do
      png = File.binread("test/files/png/test.png")
      offset = png.index("IDAT") + 100
      png.setbyte(offset, png.getbyte(offset) ^ 0xFF)

      with_media_file(png) do |file|
        assert_equal(768, file.width)
        assert_equal(1024, file.height)
        assert_equal(446_148, file.file_size)
        assert_equal(:png, file.file_ext)
        assert_equal("image/png", file.mime_type)
        assert_equal("d387f7dbde7491182f2a20d0e44403ab", file.md5)
        assert_equal("d387f7dbde7491182f2a20d0e44403ab", file.pixel_hash)
        assert_equal(true, file.is_corrupt?)
        assert_equal(true, file.is_supported?)
        assert_equal(false, file.is_animated?)
        assert_nil(file.duration)
        assert_equal(1, file.frame_count)
        assert_nil(file.frame_rate)
        assert_equal({
          "File:FileType" => "PNG",
          "PNG:ImageWidth" => 768,
          "PNG:ImageHeight" => 1024,
          "PNG:BitDepth" => 8,
          "PNG:ColorType" => "RGB",
          "PNG:Compression" => "Deflate/Inflate",
          "PNG:Filter" => "Adaptive",
          "PNG:Interlace" => "Noninterlaced",
          "PNG:VirtualImageWidth" => 768,
          "PNG:VirtualImageHeight" => 1024,
          "PNG:VirtualPageUnits" => 0,
          "PNG-pHYs:PixelsPerUnitX" => 2834,
          "PNG-pHYs:PixelsPerUnitY" => 2834,
          "PNG-pHYs:PixelUnits" => "meters",
          "Vips:Error" => "libvips error",
        }, file.metadata.to_h)
      end
    end

    should "be corrupt if the CRC is wrong" do
      png = File.binread("test/files/png/test.png")
      idat = png.index("IDAT")
      crc = idat + 4 + png[idat - 4, 4].unpack1("N")
      png.setbyte(crc, png.getbyte(crc) ^ 0xFF)

      with_media_file(png) do |file|
        assert_equal(768, file.width)
        assert_equal(1024, file.height)
        assert_equal(446_148, file.file_size)
        assert_equal(:png, file.file_ext)
        assert_equal("image/png", file.mime_type)
        assert_equal("86fa9c470bc46d29f67efe649596003e", file.md5)
        assert_equal("86fa9c470bc46d29f67efe649596003e", file.pixel_hash)
        assert_equal(true, file.is_corrupt?)
        assert_equal(true, file.is_supported?)
        assert_equal(false, file.is_animated?)
        assert_nil(file.duration)
        assert_equal(1, file.frame_count)
        assert_nil(file.frame_rate)
        assert_equal({
          "File:FileType" => "PNG",
          "PNG:ImageWidth" => 768,
          "PNG:ImageHeight" => 1024,
          "PNG:BitDepth" => 8,
          "PNG:ColorType" => "RGB",
          "PNG:Compression" => "Deflate/Inflate",
          "PNG:Filter" => "Adaptive",
          "PNG:Interlace" => "Noninterlaced",
          "PNG:VirtualImageWidth" => 768,
          "PNG:VirtualImageHeight" => 1024,
          "PNG:VirtualPageUnits" => 0,
          "PNG-pHYs:PixelsPerUnitX" => 2834,
          "PNG-pHYs:PixelsPerUnitY" => 2834,
          "PNG-pHYs:PixelUnits" => "meters",
          "Vips:Error" => "libvips error",
        }, file.metadata.to_h)
      end
    end
  end

  context "a PNG with other data after the IEND chunk" do
    should "have the same pixel hash as without it" do
      with_media_file(File.binread("test/files/png/test.png") + File.binread("test/files/archive/directory.zip")) do |file|
        assert_equal(768, file.width)
        assert_equal(1024, file.height)
        assert_equal(446_646, file.file_size)
        assert_equal(:png, file.file_ext)
        assert_equal("image/png", file.mime_type)
        assert_equal("15bf8c23c58459d01b8ad2c232f5cbfd", file.md5)
        assert_equal("d351db38efb2697d355cf89853099539", file.pixel_hash)
        assert_equal(false, file.is_corrupt?)
        assert_equal(true, file.is_supported?)
        assert_equal(false, file.is_animated?)
        assert_nil(file.duration)
        assert_equal(1, file.frame_count)
        assert_nil(file.frame_rate)
        assert_equal({
          "File:FileType" => "PNG",
          "PNG:ImageWidth" => 768,
          "PNG:ImageHeight" => 1024,
          "PNG:BitDepth" => 8,
          "PNG:ColorType" => "RGB",
          "PNG:Compression" => "Deflate/Inflate",
          "PNG:Filter" => "Adaptive",
          "PNG:Interlace" => "Noninterlaced",
          "PNG:VirtualImageWidth" => 768,
          "PNG:VirtualImageHeight" => 1024,
          "PNG:VirtualPageUnits" => 0,
          "PNG-pHYs:PixelsPerUnitX" => 2834,
          "PNG-pHYs:PixelsPerUnitY" => 2834,
          "PNG-pHYs:PixelUnits" => "meters",
          "ExifTool:Warning" => "[minor] Trailer data after PNG IEND chunk",
        }, file.metadata.to_h)
      end
    end
  end

  context "a PNG whose header claims a size bigger than the upload limits" do
    should "not be decoded" do
      chunk = ->(type, data) { [data.bytesize, type, data, Zlib.crc32(type + data)].pack("Na4a*N") }
      png = "\x89PNG\r\n\x1A\n".b + chunk.call("IHDR", [60_000, 60_000, 8, 2, 0, 0, 0].pack("NNCCCCC")) +
        chunk.call("IDAT", Zlib::Deflate.deflate("\0" * 1000)) + chunk.call("IEND", "")

      with_media_file(png) do |file|
        assert_equal(60_000, file.width)
        assert_equal(60_000, file.height)
        assert_equal(74, file.file_size)
        assert_equal(:png, file.file_ext)
        assert_equal("image/png", file.mime_type)
        assert_equal("1d9557d1cfd365fa242adfc251952d60", file.md5)
        assert_equal("1d9557d1cfd365fa242adfc251952d60", file.pixel_hash)
        assert_equal(false, file.is_corrupt?)
        assert_equal(true, file.is_supported?)
        assert_equal(false, file.is_animated?)
        assert_nil(file.duration)
        assert_equal(1, file.frame_count)
        assert_nil(file.frame_rate)
        assert_equal({
          "File:FileType" => "PNG",
          "PNG:ImageWidth" => 60_000,
          "PNG:ImageHeight" => 60_000,
          "PNG:BitDepth" => 8,
          "PNG:ColorType" => "RGB",
          "PNG:Compression" => "Deflate/Inflate",
          "PNG:Filter" => "Adaptive",
          "PNG:Interlace" => "Noninterlaced",
        }, file.metadata.to_h)

        error = assert_raises(MediaAsset::Error) { MediaAsset.validate_media_file!(file, create(:user)) }
        assert_match(/\AImage resolution is too large/, error.message)
      end
    end
  end
end
