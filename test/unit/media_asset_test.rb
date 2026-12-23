require "test_helper"

class MediaAssetTest < ActiveSupport::TestCase
  def assert_tag_match(assets, query)
    assert_equal(assets.map(&:id), MediaAsset.ai_tags_match(query, current_user: User.anonymous).order(id: :desc).pluck("id"))
  end

  context "MediaAsset" do
    context "during validation" do
      subject { build(:media_asset) }

      should define_enum_for(:status).with_default(:active)
      should allow_value("jpg").for(:file_ext)
      should_not allow_value("exe").for(:file_ext).with_message("File is not an image or video")
      should validate_comparison_of(:file_size).is_greater_than(0)
      should validate_comparison_of(:image_width).is_greater_than(0)
      should validate_comparison_of(:image_height).is_greater_than(0)
    end

    context "the file key" do
      should "be a random 12-character alphanumeric string" do
        asset = MediaAsset.create!(attributes_for(:media_asset).except(:file_key))

        assert_match(/\A[0-9A-Za-z]{12}\z/, asset.file_key)
        assert_not_equal(MediaAsset.generate_file_key, MediaAsset.generate_file_key)
      end

      should "not be allowed to be the wrong length" do
        asset = build(:media_asset, file_key: "iuQRl7d7n")

        assert_not(asset.valid?)
        assert_equal(["File key is the wrong length (should be 12 characters)"], asset.errors.full_messages)
      end

      should "not stop assets with old 9-character keys from being updated" do
        asset = create(:media_asset)
        asset.update_columns(file_key: "iuQRl7d7n") # rubocop:disable Rails/SkipsModelValidations
        asset.reload.update!(status: :deleted)

        assert_equal("iuQRl7d7n", asset.reload.file_key)
      end
    end

    should "be public by default" do
      assert_equal(true, MediaAsset.new.is_public)
    end

    should "not delete the files of failed uploads of the same image when they're stored under the same names" do
      # Like StorageManager::Rclone, fail when deleting a missing file.
      storage = Danbooru.config.storage_manager
      storage.define_singleton_method(:delete) do |path|
        raise Errno::ENOENT, path unless File.exist?(full_path(path))
        super(path)
      end

      failed_asset = MediaAsset.upload!("test/files/jpg/test.jpg")
      failed_asset.update!(status: :failed)
      asset = MediaAsset.upload!("test/files/jpg/test.jpg")
      asset.trash!(create(:admin_user))

      assert_equal(true, asset.reload.deleted?)
      files = Dir.glob("#{@temp_dir}/**/*").reject { |path| File.directory?(path) }
      assert_equal(asset.variants.map { |variant| "#{@temp_dir}/trash#{variant.file_path}" }.sort, files.sort)
    end

    context "stored by file key" do
      setup do
        # /original/iu/Q/iuQRl7d7nX2b.jpg
        Danbooru.config.define_singleton_method(:media_asset_file_path) { |variant| "/#{variant.type}/#{variant.file_key[0..1]}/#{variant.file_key[2]}/#{variant.file_key}.#{variant.file_ext}" }
      end

      teardown do
        Danbooru.config.singleton_class.remove_method(:media_asset_file_path)
      end

      should "delete the files of failed uploads of the same image when the asset is expunged" do
        failed_asset = MediaAsset.upload!("test/files/jpg/test.jpg")
        failed_asset.update!(status: :failed)
        asset = MediaAsset.upload!("test/files/jpg/test.jpg")
        asset.expunge!(create(:admin_user))

        assert_equal([], Dir.glob("#{@temp_dir}/**/*").reject { |path| File.directory?(path) })
      end

      should "delete the files of failed uploads of the same image when the asset is deleted" do
        failed_asset = MediaAsset.upload!("test/files/jpg/test.jpg")
        failed_asset.update!(status: :failed)
        asset = MediaAsset.upload!("test/files/jpg/test.jpg")
        asset.trash!(create(:admin_user))

        files = Dir.glob("#{@temp_dir}/**/*").reject { |path| File.directory?(path) }
        assert_equal(asset.variants.map { |variant| "#{@temp_dir}/trash#{variant.file_path}" }.sort, files.sort)
      end
    end

    context "searching" do
      setup do
        @asset1 = create(:media_asset, image_width: 720, image_height: 1280, file_size: 1.megabyte, file_ext: "jpg", created_at: Time.zone.now, media_metadata: build(:media_metadata, metadata: { "File:FileType" => "JPEG" }))
        @asset2 = create(:media_asset, image_width: 1920, image_height: 1080, file_size: 2.megabytes, file_ext: "png", duration: 3.0, created_at: Time.zone.parse("2022-01-01"), media_metadata: build(:media_metadata, metadata: { "File:FileType" => "PNG" }))
        @tag = build(:tag, name: "rating:g")
        @tag.save(validate: false)
        @ai_tag = create(:ai_tag, media_asset: @asset1, tag: @tag, score: 100)
      end

      should "return assets for the id: metatag" do
        assert_tag_match([@asset1], "id:#{@asset1.id}")
      end

      should "return assets for the md5: metatag" do
        assert_tag_match([@asset1], "md5:#{@asset1.md5}")
      end

      should "return assets for the pixelhash: metatag" do
        assert_tag_match([@asset1], "pixelhash:#{@asset1.pixel_hash}")
      end

      should "return assets for the width: metatag" do
        assert_tag_match([@asset1], "width:#{@asset1.image_width}")
      end

      should "return assets for the height: metatag" do
        assert_tag_match([@asset1], "height:#{@asset1.image_height}")
      end

      should "return assets for the duration: metatag" do
        assert_tag_match([@asset2], "duration:3")
      end

      should "return assets for the mpixels: metatag" do
        assert_tag_match([@asset1], "mpixels:#{(@asset1.image_width * @asset1.image_height) / 1_000_000.0}")
      end

      should "return assets for the ratio: metatag" do
        assert_tag_match([@asset1], "ratio:#{@asset1.image_width.to_f / @asset1.image_height}")
      end

      should "not fail for the ratio: metatag when an asset has a height of 0" do
        @asset2.update_columns(image_width: 0, image_height: 0) # rubocop:disable Rails/SkipsModelValidations

        assert_tag_match([@asset1], "ratio:9:16")
        assert_tag_match([], "ratio:16:9")
      end

      should "return assets for the filesize: metatag" do
        assert_tag_match([@asset1], "filesize:1mb")
      end

      should "return assets for the filetype: metatag" do
        assert_tag_match([@asset1], "filetype:jpg")
      end

      should "return assets for the date: tag" do
        assert_tag_match([@asset2], "date:2022-01-01")
      end

      should "return assets for the age: tag" do
        assert_tag_match([@asset1], "age:<1minute")
      end

      should "return assets for the status: tag" do
        assert_tag_match([@asset2, @asset1], "status:active")
      end

      should "return assets for the is: tag" do
        assert_tag_match([@asset1], "is:jpg")
        assert_tag_match([@asset2, @asset1], "is:active")
        assert_tag_match([@asset2, @asset1], "is:Active")
        assert_tag_match([@asset1], "is:JPG")
      end

      should "return assets for the exif: tag" do
        assert_tag_match([@asset2, @asset1], "exif:File:FileType")
        assert_tag_match([@asset1], "exif:File:FileType=JPEG")
      end

      should "treat unsupported metatags as regular tags" do
        assert_tag_match([@asset1], "rating:g")
        assert_tag_match([], "pool:none")
        assert_tag_match([], "parent:none")
        assert_tag_match([], "user:bkub")
        assert_tag_match([], "fav:bkub")
      end

      should "return nothing for searches with too many terms" do
        assert_tag_match([@asset1], (1..9).map { "nomatch#{it}" }.push("rating:g").join(" or "))
        assert_tag_match([], (1..10).map { "nomatch#{it}" }.push("rating:g").join(" or "))
      end

      should "raise an error for invalid metatag values" do
        assert_raises(Searchable::SearchError) { MediaAsset.ai_tags_match("-id:foo", current_user: User.anonymous) }
        assert_raises(Searchable::SearchError) { MediaAsset.ai_tags_match("solo,foo%", current_user: User.anonymous) }
      end

      should "not limit the number of terms in ai_tags_match?" do
        assert(@asset1.ai_tags_match?((1..20).map { "nomatch#{it}" }.push("rating:g").join(" or ")))
      end
    end

    context "uploading a file" do
      should "delete the temp files" do
        MediaFile.open("test/files/jpg/test.jpg") { |file| MediaAsset.upload!(file) }

        assert_equal([], Dir.glob("#{Dir.tmpdir}/danbooru-image-preview-ecef68c44edb8a0d6a3070b5f8e8ee76-*"))
      end
    end

    context "validating a media file" do
      should "fail with a timeout error if reading the image times out" do
        ExternalCommand.stubs(:run).raises(ExternalCommand::TimeoutError, "ruby timed out after 60 seconds")
        image = MediaFile.open("test/files/jpg/test.jpg")

        error = assert_raises(MediaAsset::Error) { MediaAsset.validate_media_file!(image, create(:user)) }
        assert_equal("Image took too long to process", error.message)
      end

      should "fail with a timeout error if reading the video times out" do
        stub_const(FFmpeg, :DECODE_TIMEOUT, 0.001.seconds) do
          video = MediaFile.open("test/files/mp4/test-300x300.mp4")

          error = assert_raises(MediaAsset::Error) { MediaAsset.validate_media_file!(video, create(:user)) }
          assert_equal("Video took too long to process", error.message)
        end
      end

      should "fail with a too large error for WebPs over the max WebP resolution" do
        stub_const(MediaAsset, :MAX_WEBP_RESOLUTION, 1_000) do
          image = MediaFile.open("test/files/webp/test.webp")

          error = assert_raises(MediaAsset::Error) { MediaAsset.validate_media_file!(image, create(:user)) }
          assert_equal("Image is too large to decode (resolution: #{(image.resolution / 1_000_000.0).round(1)} megapixels (#{image.width}x#{image.height}); max: 0 megapixels)", error.message)
        end
      end

      should "check the resolution limit against the raw dimensions of anamorphic videos" do
        stub_const(MediaAsset, :MAX_IMAGE_RESOLUTION, 40_000) do
          video = MediaFile.open("test/files/mp4/test-300x200-anamorphic.mp4")

          error = assert_raises(MediaAsset::Error) { MediaAsset.validate_media_file!(video, create(:user)) }
          assert_equal("Image resolution is too large (resolution: 0.1 megapixels (300x200); max: 0 megapixels)", error.message)
        end
      end

      should "check the width limit against the raw dimensions of anamorphic videos" do
        stub_const(MediaAsset, :MAX_IMAGE_WIDTH, 200) do
          video = MediaFile.open("test/files/mp4/test-300x200-anamorphic.mp4")

          error = assert_raises(MediaAsset::Error) { MediaAsset.validate_media_file!(video, create(:user)) }
          assert_equal("Image width is too large (width: 300; max width: 200)", error.message)
        end
      end
    end
  end
end
