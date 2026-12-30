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

    should "delete a failed upload when another failed upload of the same image is stored under the same names" do
      # Like StorageManager::Rclone, fail when deleting a missing file.
      storage = Danbooru.config.storage_manager
      storage.define_singleton_method(:delete) do |path|
        raise Errno::ENOENT, path unless File.exist?(full_path(path))
        super(path)
      end

      MediaAsset.upload!("test/files/jpg/test.jpg").update!(status: :failed)
      asset = MediaAsset.upload!("test/files/jpg/test.jpg")
      asset.update!(status: :failed)
      asset.expunge!(create(:admin_user))

      assert_equal(true, asset.reload.expunged?)
      assert_equal([], Dir.glob("#{@temp_dir}/**/*").reject { |path| File.directory?(path) })
    end

    context "when its files can't be deleted" do
      setup do
        @asset = MediaAsset.upload!("test/files/jpg/test.jpg")
        Danbooru.config.storage_manager.define_singleton_method(:delete) { |_path| raise Errno::EACCES }
      end

      should "be marked as failed instead of expunged" do
        assert_raises(Errno::EACCES) { @asset.expunge!(create(:admin_user)) }

        assert_equal("failed", @asset.reload.status)
        assert_equal(false, ModAction.exists?(category: "media_asset_expunge"))
      end
    end

    context "the AI rating" do
      setup do
        @asset = create(:media_asset)
      end

      should "be the rating with the highest score" do
        create(:ai_tag, media_asset: @asset, score: 100)
        create(:ai_tag, media_asset: @asset, tag: build(:tag, name: "rating:s").tap { it.save!(validate: false) }, score: 20)
        create(:ai_tag, media_asset: @asset, tag: build(:tag, name: "rating:q").tap { it.save!(validate: false) }, score: 70)

        assert_equal({ "s" => 20, "q" => 70 }, @asset.ai_ratings)
        assert_equal(["q", 70], @asset.ai_rating)
        assert_equal(2, @asset.ai_rating_id)
        assert_equal("Questionable", @asset.pretty_ai_rating)
        assert_equal(true, @asset.is_ai_nsfw?)
      end

      should "be General for assets without AI tags" do
        assert_equal(["g", 0], @asset.ai_rating)
        assert_equal("General", @asset.pretty_ai_rating)
        assert_equal(false, @asset.is_ai_nsfw?)
      end
    end

    context "a variant" do
      should "have a sample- prefix in the file name of samples" do
        asset = build(:media_asset, md5: "ecef68c44edb8a0d6a3070b5f8e8ee76", file_ext: "png")

        assert_equal("sample-ecef68c44edb8a0d6a3070b5f8e8ee76.jpg", asset.variant(:sample).file_name)
        assert_equal("ecef68c44edb8a0d6a3070b5f8e8ee76.png", asset.variant(:original).file_name)
        assert_equal("ecef68c44edb8a0d6a3070b5f8e8ee76.webp", asset.variant(:"720x720").file_name)
      end
    end

    context "#source_urls" do
      should "return the page URLs of recognized sites the asset was uploaded from" do
        asset = create(:media_asset)
        create(:upload_media_asset, media_asset: asset, source_url: "https://i.pximg.net/img-original/img/2014/10/03/18/10/20/46324488_p0.png")
        create(:upload_media_asset, media_asset: asset, source_url: "https://example.com/image.jpg")
        create(:upload_media_asset, media_asset: asset, source_url: "file://image.jpg")

        assert_equal(["https://www.pixiv.net/artworks/46324488"], asset.source_urls)
      end
    end

    should "keep the files shared with a newer upload of the same image until that upload is expunged too" do
      backup_storage = StorageManager::Local.new(base_dir: "#{@temp_dir}/backup")
      Danbooru.config.stubs(:backup_storage_manager).returns(backup_storage)

      failed_asset = MediaAsset.upload!("test/files/jpg/test.jpg")
      failed_asset.update!(status: :failed)
      asset = MediaAsset.upload!("test/files/jpg/test.jpg")
      failed_asset.expunge!(create(:admin_user))

      files = Dir.glob("#{@temp_dir}/**/*").reject { |path| File.directory?(path) }
      assert_equal(asset.variants.flat_map { |variant| ["#{@temp_dir}#{variant.file_path}", "#{@temp_dir}/backup#{variant.file_path}"] }.sort, files.sort)

      asset.expunge!(create(:admin_user))

      assert_equal([], Dir.glob("#{@temp_dir}/**/*").reject { |path| File.directory?(path) })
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

    context "with originals stored by file key and thumbnails stored by md5" do
      setup do
        Danbooru.config.define_singleton_method(:media_asset_file_path) do |variant|
          name = (variant.type == :original) ? variant.file_key : variant.md5
          "/#{variant.type}/#{name}.#{variant.file_ext}"
        end

        @failed_asset = MediaAsset.upload!("test/files/jpg/test.jpg")
        @failed_asset.update!(status: :failed)
        @asset = MediaAsset.upload!("test/files/jpg/test.jpg")
      end

      teardown do
        Danbooru.config.singleton_class.remove_method(:media_asset_file_path)
      end

      should "keep the thumbnails of a newer upload of the same image when a failed upload is expunged" do
        @failed_asset.expunge!(create(:admin_user))

        files = Dir.glob("#{@temp_dir}/**/*").reject { |path| File.directory?(path) }
        assert_equal(@asset.variants.map { |variant| "#{@temp_dir}#{variant.file_path}" }.sort, files.sort)
      end

      should "keep the thumbnails of a newer upload of the same image when a failed upload is deleted" do
        @failed_asset.trash!(create(:admin_user))

        files = Dir.glob("#{@temp_dir}/**/*").reject { |path| File.directory?(path) }
        expected_files = @asset.variants.map { |variant| "#{@temp_dir}#{variant.file_path}" }
        expected_files += ["#{@temp_dir}/trash#{@failed_asset.original.file_path}"]
        assert_equal(expected_files.sort, files.sort)
      end
    end

    context "with originals stored by md5 and thumbnails stored by file key" do
      setup do
        Danbooru.config.define_singleton_method(:media_asset_file_path) do |variant|
          name = (variant.type == :original) ? variant.md5 : variant.file_key
          "/#{variant.type}/#{name}.#{variant.file_ext}"
        end

        @failed_asset = MediaAsset.upload!("test/files/jpg/test.jpg")
        @failed_asset.update!(status: :failed)
        @asset = MediaAsset.upload!("test/files/jpg/test.jpg")
      end

      teardown do
        Danbooru.config.singleton_class.remove_method(:media_asset_file_path)
      end

      should "delete the thumbnails of a failed upload when it's expunged" do
        @failed_asset.expunge!(create(:admin_user))

        files = Dir.glob("#{@temp_dir}/**/*").reject { |path| File.directory?(path) }
        assert_equal(@asset.variants.map { |variant| "#{@temp_dir}#{variant.file_path}" }.sort, files.sort)
      end

      should "delete the thumbnails of failed uploads of the same image when the asset is deleted" do
        @asset.trash!(create(:admin_user))

        files = Dir.glob("#{@temp_dir}/**/*").reject { |path| File.directory?(path) }
        assert_equal(@asset.variants.map { |variant| "#{@temp_dir}/trash#{variant.file_path}" }.sort, files.sort)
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

      should "let members search for a list of MD5s in any case" do
        asset1 = create(:media_asset, md5: "a" * 32)
        asset2 = create(:media_asset, md5: "b" * 32)
        create(:media_asset, md5: "c" * 32)

        assert_equal([asset2, asset1], MediaAsset.ai_tags_match("md5:#{"A" * 32},#{"b" * 32}", current_user: create(:user)).order(id: :desc))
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
        assert_tag_match([], "is:foo")
      end

      should "return assets for the exif: tag" do
        assert_tag_match([@asset2, @asset1], "exif:File:FileType")
        assert_tag_match([@asset1], "exif:File:FileType=JPEG")
      end

      should "return assets for searches with several exif: values" do
        asset1 = create(:media_asset, media_metadata: build(:media_metadata, metadata: { "File:Foo" => 3, "File:Bar" => 9 }))
        asset2 = create(:media_asset, media_metadata: build(:media_metadata, metadata: { "File:Foo" => 3, "File:Bar" => 5 }))
        asset3 = create(:media_asset, media_metadata: build(:media_metadata, metadata: { "File:Foo" => 1, "File:Bar" => 7 }))
        asset4 = create(:media_asset, media_metadata: build(:media_metadata, metadata: { "File:Foo" => 2, "File:Bar" => 7 }))

        assert_tag_match([asset1], "exif:File:Foo=3 exif:File:Bar=9")
        assert_tag_match([asset3, asset2, asset1], "exif:File:Foo=3 or exif:File:Foo=1")
        assert_tag_match([asset1], "exif:File:Foo=3 -exif:File:Bar=5")
        assert_tag_match([asset4, @asset2, @asset1], "-(exif:File:Foo=3 or exif:File:Foo=1)")
      end

      should "only match tags with at least 50% confidence by default" do
        tag = create(:tag, name: "solo")
        create(:ai_tag, media_asset: @asset1, tag: tag, score: 50)
        create(:ai_tag, media_asset: @asset2, tag: tag, score: 49)

        assert_tag_match([@asset1], "solo")
        assert_tag_match([@asset2], "-solo")
      end

      should "match tags with the given confidence" do
        tag = create(:tag, name: "solo")
        create(:ai_tag, media_asset: @asset1, tag: tag, score: 80)
        create(:ai_tag, media_asset: @asset2, tag: tag, score: 20)

        assert_tag_match([@asset1], "solo,80%")
        assert_tag_match([@asset2], "solo,<30%")
        assert_tag_match([@asset2, @asset1], "solo,>=20")
        assert_tag_match([@asset2], "-solo,80%")
      end

      should "match every tag in a search with several tags" do
        create(:ai_tag, media_asset: @asset1, tag: create(:tag, name: "solo"), score: 100)
        create(:ai_tag, media_asset: @asset2, tag: @tag, score: 100)

        assert_tag_match([@asset1], "rating:g solo")
        assert_tag_match([@asset2], "rating:g -solo")
        assert_tag_match([@asset2, @asset1], "solo or filetype:png")
      end

      should "not support wildcards" do
        create(:ai_tag, media_asset: @asset1, tag: create(:tag, name: "solo"), score: 100)

        assert_tag_match([], "sol*")
      end

      should "find assets with at least the given min_score" do
        tag = create(:tag, name: "solo")
        create(:ai_tag, media_asset: @asset1, tag: tag, score: 80)
        create(:ai_tag, media_asset: @asset2, tag: tag, score: 20)

        assert_search_equals([@asset1], ai_tags_match: "solo")
        assert_equal([@asset1, @asset2], MediaAsset.search({ ai_tags_match: "solo", min_score: "20" }, User.anonymous).sort_by(&:id))
        assert_search_equals([], ai_tags_match: "solo", min_score: "81")
      end

      should "sort by the given order" do
        assert_search_equals([@asset2, @asset1], order: "id")
        assert_search_equals([@asset1, @asset2], order: "id_asc")
      end

      should "treat unsupported metatags as regular tags" do
        assert_tag_match([@asset1], "rating:g")
        assert_tag_match([], "pool:none")
        assert_tag_match([], "parent:none")
        assert_tag_match([], "user:bkub")
        assert_tag_match([], "fav:bkub")
      end

      should "not apply one tag's score to the other tags" do
        create(:ai_tag, media_asset: @asset1, tag: create(:tag, name: "1girl"), score: 95)
        create(:ai_tag, media_asset: @asset1, tag: create(:tag, name: "solo"), score: 60)

        assert_tag_match([@asset1], "1girl,>90 solo")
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

    context "#regenerate! method" do
      setup do
        @media_asset = MediaAsset.upload!("test/files/dupes/countergirl-progressive.jpg")
        @pixel_hash = @media_asset.pixel_hash
        assert_not_equal(@media_asset.md5, @pixel_hash)
      end

      should "keep the same pixel hash" do
        @media_asset.regenerate!(files: false, ai_tags: false)

        assert_equal(@pixel_hash, @media_asset.reload.pixel_hash)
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

      should "fail for images that are too tall" do
        stub_const(MediaAsset, :MAX_IMAGE_HEIGHT, 200) do
          image = MediaFile.open("test/files/jpg/test.jpg")

          error = assert_raises(MediaAsset::Error) { MediaAsset.validate_media_file!(image, create(:user)) }
          assert_equal("Image height is too large (height: 335; max height: 200)", error.message)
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
