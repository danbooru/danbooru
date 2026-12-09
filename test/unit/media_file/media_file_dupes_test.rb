require "test_helper"

class MediaFileDupesTest < ActiveSupport::TestCase
  context "Pixel hashes" do
    should "stay the same" do
      should_have_pixel_hashes(
        "dupes",
        "test/files/dupes/black-100x200.png" => "d7fccdb09eb17ed57ee2aaeff165e415",
        "test/files/dupes/black-200x100.png" => "c1d32710ce71b7c02a9d943e1113b31f",
        "test/files/dupes/countergirl-adobergb.jpg" => "5248da00038eb4b74b63c79a446775a0",
        "test/files/dupes/countergirl-baseline.jpg" => "c135caa2229b6d43d06179503f70ed74",
        "test/files/dupes/countergirl-grey-srgb.png" => "d007f30f42cb7c5835fb3d0d9c24587e",
        "test/files/dupes/countergirl-grey.png" => "d007f30f42cb7c5835fb3d0d9c24587e",
        "test/files/dupes/countergirl-no-exif.jpg" => "c135caa2229b6d43d06179503f70ed74",
        "test/files/dupes/countergirl-no-exif.png" => "2981edc81606af5552b9cd2db0a60a2c",
        "test/files/dupes/countergirl-p3.jpg" => "0d45a5397a9180e66be27cf8abaa1c74",
        "test/files/dupes/countergirl-progressive.jpg" => "c135caa2229b6d43d06179503f70ed74",
        "test/files/dupes/countergirl-prophoto.jpg" => "d55a89f6780cb8d2c630a0909ae67f2b",
        "test/files/dupes/countergirl-rgb-gray.jpg" => "c135caa2229b6d43d06179503f70ed74",
        "test/files/dupes/countergirl-srgb.jpg" => "b0f7550b021e7eed2f81701b629ea553",
        "test/files/dupes/countergirl-whitebg-alpha.png" => "5199b09cccde8a33c3d204413f5450d9",
        "test/files/dupes/countergirl-whitebg-noalpha.gif" => "5199b09cccde8a33c3d204413f5450d9",
        "test/files/dupes/countergirl-whitebg-noalpha.png" => "5199b09cccde8a33c3d204413f5450d9",
        "test/files/dupes/countergirl.gif" => "2981edc81606af5552b9cd2db0a60a2c",
        "test/files/dupes/countergirl.png" => "2981edc81606af5552b9cd2db0a60a2c",
      )
    end
  end

  context "Previews" do
    should "be generated properly" do
      should_generate_previews(
        "dupes",
        "test/files/dupes/black-100x200.png" => [75, 150, "0aba6db1792096f3427a330b540fa8f1"],
        "test/files/dupes/black-200x100.png" => [150, 75, "4920e2cf365d7abcfcf41dde3eec0941"],
        "test/files/dupes/countergirl-adobergb.jpg" => [45, 100, "0579f5205d8f0d3e27cff83f2144c49f"],
        "test/files/dupes/countergirl-baseline.jpg" => [45, 100, "605dc442e70d50eff5e21f0c2b44eb2f"],
        "test/files/dupes/countergirl-grey-srgb.png" => [45, 100, "ddf2a3526c54f95f80696f2eba3fd738"],
        "test/files/dupes/countergirl-grey.png" => [45, 100, "ddf2a3526c54f95f80696f2eba3fd738"],
        "test/files/dupes/countergirl-no-exif.jpg" => [45, 100, "605dc442e70d50eff5e21f0c2b44eb2f"],
        "test/files/dupes/countergirl-no-exif.png" => [45, 100, "d451c596076f0b788b69456c2396b7ab"],
        "test/files/dupes/countergirl-p3.jpg" => [45, 100, "cd8db2b3e729391023577c44172097c6"],
        "test/files/dupes/countergirl-progressive.jpg" => [45, 100, "605dc442e70d50eff5e21f0c2b44eb2f"],
        "test/files/dupes/countergirl-prophoto.jpg" => [45, 100, "d81d0bbac9ddabfa30fd85a7f794d881"],
        "test/files/dupes/countergirl-rgb-gray.jpg" => [45, 100, "605dc442e70d50eff5e21f0c2b44eb2f"],
        "test/files/dupes/countergirl-srgb.jpg" => [45, 100, "6f16a13cba49d2cfd27915d9b52ba688"],
        "test/files/dupes/countergirl-whitebg-alpha.png" => [45, 100, "d451c596076f0b788b69456c2396b7ab"],
        "test/files/dupes/countergirl-whitebg-noalpha.gif" => [45, 100, "d451c596076f0b788b69456c2396b7ab"],
        "test/files/dupes/countergirl-whitebg-noalpha.png" => [45, 100, "d451c596076f0b788b69456c2396b7ab"],
        "test/files/dupes/countergirl.gif" => [45, 100, "d451c596076f0b788b69456c2396b7ab"],
        "test/files/dupes/countergirl.png" => [45, 100, "d451c596076f0b788b69456c2396b7ab"],
      )
    end

    should "be generated properly as WebP" do
      should_generate_previews(
        "dupes",
        format: :webp,
        "test/files/dupes/black-100x200.png" => [100, 200, "d7fccdb09eb17ed57ee2aaeff165e415"],
        "test/files/dupes/black-200x100.png" => [200, 100, "c1d32710ce71b7c02a9d943e1113b31f"],
        "test/files/dupes/countergirl-adobergb.jpg" => [45, 100, "b09a2430d3dbb97d61ae666f740b0b0f"],
        "test/files/dupes/countergirl-baseline.jpg" => [45, 100, "733939b2412aa9cdef7bce5d5465f337"],
        "test/files/dupes/countergirl-grey-srgb.png" => [45, 100, "d1e742b9fd89985e3686d3c37d1372d9"],
        "test/files/dupes/countergirl-grey.png" => [45, 100, "d1e742b9fd89985e3686d3c37d1372d9"],
        "test/files/dupes/countergirl-no-exif.jpg" => [45, 100, "733939b2412aa9cdef7bce5d5465f337"],
        "test/files/dupes/countergirl-no-exif.png" => [45, 100, "d4e4a49faa02602fba29cb157e67df6f"],
        "test/files/dupes/countergirl-p3.jpg" => [45, 100, "2943d595275a05d560bc0bfa8feb37b7"],
        "test/files/dupes/countergirl-progressive.jpg" => [45, 100, "733939b2412aa9cdef7bce5d5465f337"],
        "test/files/dupes/countergirl-prophoto.jpg" => [45, 100, "ff5e07db0ec2f69cb28208b70aab5a9d"],
        "test/files/dupes/countergirl-rgb-gray.jpg" => [45, 100, "733939b2412aa9cdef7bce5d5465f337"],
        "test/files/dupes/countergirl-srgb.jpg" => [45, 100, "09999fadb2b16c6dc1006eddc6e5f817"],
        "test/files/dupes/countergirl-whitebg-alpha.png" => [45, 100, "d4e4a49faa02602fba29cb157e67df6f"],
        "test/files/dupes/countergirl-whitebg-noalpha.gif" => [45, 100, "d4e4a49faa02602fba29cb157e67df6f"],
        "test/files/dupes/countergirl-whitebg-noalpha.png" => [45, 100, "d4e4a49faa02602fba29cb157e67df6f"],
        "test/files/dupes/countergirl.gif" => [45, 100, "d4e4a49faa02602fba29cb157e67df6f"],
        "test/files/dupes/countergirl.png" => [45, 100, "d4e4a49faa02602fba29cb157e67df6f"],
      )
    end
  end

  context "#pixel_hash" do
    should "compute the same pixel hash for images with different EXIF metadata" do
      assert_equal("1839af48fab8688cf72653d6ac4b52ab", MediaFile.md5("test/files/dupes/countergirl-baseline.jpg"))
      assert_equal("fa00b3cc4152933bf98692045fc59a6f", MediaFile.md5("test/files/dupes/countergirl-no-exif.jpg"))

      assert_equal("c135caa2229b6d43d06179503f70ed74", MediaFile.pixel_hash("test/files/dupes/countergirl-baseline.jpg"))
      assert_equal("c135caa2229b6d43d06179503f70ed74", MediaFile.pixel_hash("test/files/dupes/countergirl-no-exif.jpg"))
    end

    should "compute the same pixel hash for progressive and baseline encoded JPEGs" do
      assert_equal("1839af48fab8688cf72653d6ac4b52ab", MediaFile.md5("test/files/dupes/countergirl-baseline.jpg"))
      assert_equal("264cb22336ceaddf8bf2b1ba6d472bb0", MediaFile.md5("test/files/dupes/countergirl-progressive.jpg"))

      assert_equal("c135caa2229b6d43d06179503f70ed74", MediaFile.pixel_hash("test/files/dupes/countergirl-baseline.jpg"))
      assert_equal("c135caa2229b6d43d06179503f70ed74", MediaFile.pixel_hash("test/files/dupes/countergirl-progressive.jpg"))
    end

    should "compute the same pixel hash for greyscale and sRGB images" do
      assert_equal("1073acb0a8a59139a687360bf9031c7f", MediaFile.md5("test/files/dupes/countergirl-grey.png"))
      assert_equal("632766b7230cc2844cf36fa14d2bf765", MediaFile.md5("test/files/dupes/countergirl-grey-srgb.png"))

      assert_equal("d007f30f42cb7c5835fb3d0d9c24587e", MediaFile.pixel_hash("test/files/dupes/countergirl-grey.png"))
      assert_equal("d007f30f42cb7c5835fb3d0d9c24587e", MediaFile.pixel_hash("test/files/dupes/countergirl-grey-srgb.png"))
    end

    should "compute the same pixel hash for a color image with an incompatible greyscale color profile" do
      assert_equal("c135caa2229b6d43d06179503f70ed74", MediaFile.pixel_hash("test/files/dupes/countergirl-no-exif.jpg"))
      assert_equal("c135caa2229b6d43d06179503f70ed74", MediaFile.pixel_hash("test/files/dupes/countergirl-rgb-gray.jpg"))
    end

    should "compute the same pixel hash for images with a transparent alpha channel" do
      assert_equal("cc2e12de5c11afad72540c230e9dea37", MediaFile.md5("test/files/dupes/countergirl.gif"))
      assert_equal("af529aa2250b21fcb37b781a246937e5", MediaFile.md5("test/files/dupes/countergirl.png"))
      assert_equal("830eeb693d0f575ac76c92ed223dc3d8", MediaFile.md5("test/files/dupes/countergirl-no-exif.png"))

      assert_equal("2981edc81606af5552b9cd2db0a60a2c", MediaFile.pixel_hash("test/files/dupes/countergirl.gif"))
      assert_equal("2981edc81606af5552b9cd2db0a60a2c", MediaFile.pixel_hash("test/files/dupes/countergirl.png"))
      assert_equal("2981edc81606af5552b9cd2db0a60a2c", MediaFile.pixel_hash("test/files/dupes/countergirl-no-exif.png"))
    end

    should "compute the same pixel hash for images with an opaque alpha channel" do
      assert_equal("a353ab010901216b56a2be2d90fc8bfc", MediaFile.md5("test/files/dupes/countergirl-whitebg-alpha.png"))
      assert_equal("a4b5924967ace4045546def1609e9abc", MediaFile.md5("test/files/dupes/countergirl-whitebg-noalpha.gif"))
      assert_equal("058a5b03b4b22befe3813f4bc901fe1e", MediaFile.md5("test/files/dupes/countergirl-whitebg-noalpha.png"))

      assert_equal("5199b09cccde8a33c3d204413f5450d9", MediaFile.pixel_hash("test/files/dupes/countergirl-whitebg-alpha.png"))
      assert_equal("5199b09cccde8a33c3d204413f5450d9", MediaFile.pixel_hash("test/files/dupes/countergirl-whitebg-noalpha.gif"))
      assert_equal("5199b09cccde8a33c3d204413f5450d9", MediaFile.pixel_hash("test/files/dupes/countergirl-whitebg-noalpha.png"))
    end

    should "compute different pixel hashes for images with the same pixels but with different dimensions" do
      assert_equal("d7fccdb09eb17ed57ee2aaeff165e415", MediaFile.pixel_hash("test/files/dupes/black-100x200.png"))
      assert_equal("c1d32710ce71b7c02a9d943e1113b31f", MediaFile.pixel_hash("test/files/dupes/black-200x100.png"))
    end

    should "compute different pixel hashes for images with the same pixel values but with different embedded color profiles" do
      assert_equal("b0f7550b021e7eed2f81701b629ea553", MediaFile.pixel_hash("test/files/dupes/countergirl-srgb.jpg"))
      assert_equal("0d45a5397a9180e66be27cf8abaa1c74", MediaFile.pixel_hash("test/files/dupes/countergirl-p3.jpg"))
      assert_equal("d55a89f6780cb8d2c630a0909ae67f2b", MediaFile.pixel_hash("test/files/dupes/countergirl-prophoto.jpg"))
      assert_equal("5248da00038eb4b74b63c79a446775a0", MediaFile.pixel_hash("test/files/dupes/countergirl-adobergb.jpg"))
    end
  end
end
