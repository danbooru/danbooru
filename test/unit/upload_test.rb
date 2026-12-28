require "test_helper"

class UploadTest < ActiveSupport::TestCase
  def assert_tag_match(uploads, query)
    assert_equal(uploads.map(&:id), Upload.ai_tags_match(query, current_user: User.anonymous).order(id: :desc).pluck("id"))
  end

  context "Upload" do
    should "not allow unknown statuses" do
      assert_raises(ArgumentError) { build(:upload).status = "bogus" }
    end

    context "searching" do
      setup do
        @asset1 = create(:media_asset, image_width: 720, image_height: 1280, file_size: 1.megabyte, file_ext: "jpg", media_metadata: build(:media_metadata, metadata: { "File:FileType" => "JPEG" }))
        @asset2 = create(:media_asset, image_width: 1920, image_height: 1080, file_size: 2.megabytes, file_ext: "png", duration: 3.0, media_metadata: build(:media_metadata, metadata: { "File:FileType" => "PNG" }))

        @uma1 = build(:upload_media_asset, media_asset: @asset1, status: "active", created_at: Time.zone.now, source_url: "https://example.com/image.jpg")
        @uma2 = build(:upload_media_asset, media_asset: @asset2, status: "active", created_at: Time.zone.parse("2022-01-01"), source_url: "file://image.png")

        @upload1 = create(:upload, created_at: Time.zone.now, upload_media_assets: [@uma1], source: "https://example.com/posts/1")
        @upload2 = create(:upload, created_at: Time.zone.parse("2022-01-01"), upload_media_assets: [@uma2])
      end

      should "return assets for the id: metatag" do
        assert_tag_match([@upload1], "id:#{@upload1.upload_media_assets.sole.id}")
      end

      should "return assets for the md5: metatag" do
        assert_tag_match([@upload1], "md5:#{@asset1.md5}")
      end

      should "return nothing for searches with too many terms" do
        assert_tag_match([@upload1], (1..9).map { "nomatch#{it}" }.push("id:#{@upload1.upload_media_assets.sole.id}").join(" or "))
        assert_tag_match([], (1..10).map { "nomatch#{it}" }.push("id:#{@upload1.upload_media_assets.sole.id}").join(" or "))
      end

      should "return assets for the width: metatag" do
        assert_tag_match([@upload1], "width:#{@asset1.image_width}")
      end

      should "return assets for the height: metatag" do
        assert_tag_match([@upload1], "height:#{@asset1.image_height}")
      end

      should "return assets for the duration: metatag" do
        assert_tag_match([@upload2], "duration:3")
      end

      should "return assets for the mpixels: metatag" do
        assert_tag_match([@upload1], "mpixels:#{(@asset1.image_width * @asset1.image_height) / 1_000_000.0}")
      end

      should "return assets for the ratio: metatag" do
        assert_tag_match([@upload1], "ratio:#{@asset1.image_width.to_f / @asset1.image_height}")
      end

      should "return assets for the filesize: metatag" do
        assert_tag_match([@upload1], "filesize:1mb")
      end

      should "return assets for the filetype: metatag" do
        assert_tag_match([@upload1], "filetype:jpg")
      end

      should "return assets for the date: tag" do
        assert_tag_match([@upload2], "date:2022-01-01")
      end

      should "return assets for the age: tag" do
        assert_tag_match([@upload1], "age:<1minute")
      end

      should "return assets for the status: tag" do
        assert_tag_match([@upload2, @upload1], "status:active")
      end

      should "return assets for the is: tag" do
        assert_tag_match([@upload1], "is:jpg")
        assert_tag_match([@upload2, @upload1], "is:active")
        assert_tag_match([@upload2, @upload1], "is:Active")
        assert_tag_match([@upload1], "is:JPG")
      end

      should "return assets for the exif: tag" do
        assert_tag_match([@upload2, @upload1], "exif:File:FileType")
        assert_tag_match([@upload1], "exif:File:FileType=JPEG")
      end

      should "order uploads by ID" do
        assert_search_equals([@upload2, @upload1], order: "id")
      end

      should "return search for sources" do
        assert_equal([@upload1], Upload.any_source_matches("https://example.com/image.jpg"))
        assert_equal([@upload1], Upload.any_source_matches("https://example.com/posts/1"))
        assert_equal([@upload2], Upload.any_source_matches("file://image.png"))
      end
    end

    context ".prune!" do
      should "fail uploads that have been processing for more than 4 hours" do
        stuck = create(:upload, status: "processing", created_at: 5.hours.ago)
        recent = create(:upload, status: "processing", created_at: 3.hours.ago)
        completed = create(:upload, status: "completed", created_at: 5.hours.ago)

        Upload.prune!

        assert_equal(["error", "Stuck processing for more than 4 hours"], [stuck.reload.status, stuck.error])
        assert_equal("processing", recent.reload.status)
        assert_equal("completed", completed.reload.status)
      end
    end

    context "during validation" do
      subject { build(:upload) }

      should define_enum_for(:status).backed_by_column_of_type(:string).with_default(:pending)
      should normalize_attribute(:source).from("https://example.com/foo bar.jpg").to("https://example.com/foo%20bar.jpg")
      should normalize_attribute(:source).from("https://bond-live.com/en/wp-content/uploads/2024/12/Vライバー-アイキャッチ-23.png").to("https://bond-live.com/en/wp-content/uploads/2024/12/Vライバー-アイキャッチ-23.png")

      should_not allow_value("https://example.com/#{"x" * 2000}.jpg").for(:source)
      should_not allow_value("https://example.com/#{"x" * 2000}.jpg").for(:referer_url)
      should_not allow_value("https://<img src=x onerror=alert(1)>").for(:source)
      should_not allow_value('https://a"><svg/onload=alert(1)>').for(:source)
      should allow_value("https://example.com/image.jpg").for(:source)

      should "limit the length of blank URLs on file uploads" do
        file = Rack::Test::UploadedFile.new("test/files/jpg/test.jpg")
        upload = build(:upload, source: " " * 2000, referer_url: " " * 2000, files: { "0" => file })

        assert_equal(true, upload.valid?)
        upload.assign_attributes(source: " " * 2001, referer_url: " " * 2001)

        assert_equal(false, upload.valid?)
        assert_equal(["is too long (maximum is 2000 characters)"], upload.errors[:source])
        assert_equal(["is too long (maximum is 2000 characters)"], upload.errors[:referer_url])
      end

      should "not allow files with filenames that aren't valid UTF-8" do
        file = Rack::Test::UploadedFile.new("test/files/jpg/test.jpg", original_filename: "a\xFF.jpg".b)
        upload = build(:upload, source: nil, files: { "0" => file })

        assert_equal(false, upload.valid?)
        assert_equal(["'a\uFFFD.jpg' isn't a valid filename (filenames must be UTF-8)"], upload.errors[:base])
      end

      should "not allow files with filenames that contain NUL bytes" do
        file = Rack::Test::UploadedFile.new("test/files/jpg/test.jpg")
        file.stubs(:original_filename).returns("a\0b.jpg")
        upload = build(:upload, source: nil, files: { "0" => file })

        assert_equal(false, upload.valid?)
        assert_equal(["'a\uFFFDb.jpg' isn't a valid filename (filenames can't contain control characters)"], upload.errors[:base])
      end

      should "not allow files with filenames that contain control characters" do
        file = Rack::Test::UploadedFile.new("test/files/jpg/test.jpg", original_filename: "a\nb\tc\u0085.jpg")
        upload = build(:upload, source: nil, files: { "0" => file })

        assert_equal(false, upload.valid?)
        assert_equal(["'a\uFFFDb\uFFFDc\uFFFD.jpg' isn't a valid filename (filenames can't contain control characters)"], upload.errors[:base])
      end

      should "not allow files that aren't files" do
        upload = build(:upload, source: nil, files: { "0" => "foo" })

        assert_equal(false, upload.valid?)
        assert_equal(["must be a file"], upload.errors[:files])
      end
    end
  end
end
