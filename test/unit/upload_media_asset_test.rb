require "test_helper"

class UploadMediaAssetTest < ActiveSupport::TestCase
  context "during validation" do
    subject { build(:upload_media_asset) }

    should define_enum_for(:status).with_default(:pending)
    should allow_value("https://example.com/image.jpg").for(:source_url)
    should allow_value("file://image.jpg").for(:source_url)
    should_not allow_value("javascript:alert(1)").for(:source_url)
    should allow_value(nil).for(:page_url)
    should_not allow_value("file://image.jpg").for(:page_url)
  end

  context "searching" do
    setup do
      @jpg = create(:upload_media_asset, status: "active", media_asset: create(:media_asset, file_ext: "jpg"))
      @png = create(:upload_media_asset, status: "failed", media_asset: create(:media_asset, file_ext: "png"))
    end

    should "find uploads by status or file type for the is: metatag" do
      assert_equal([@jpg], UploadMediaAsset.is_matches("Active"))
      assert_equal([@png], UploadMediaAsset.joins(:media_asset).is_matches("png"))
      assert_equal([], UploadMediaAsset.is_matches("foo"))
    end

    should "sort by ID" do
      assert_search_equals([@png, @jpg], order: "id_desc")
      assert_search_equals([@jpg, @png], order: "id_asc")
    end
  end

  context "UploadMediaAsset.prune!" do
    should "only fail uploads that have been processing for more than 4 hours" do
      stuck = create(:upload_media_asset, status: "processing", created_at: 5.hours.ago)
      recent = create(:upload_media_asset, status: "processing", created_at: 3.hours.ago)
      finished = create(:upload_media_asset, status: "active", created_at: 5.hours.ago)
      UploadMediaAsset.prune!

      assert_equal("failed", stuck.reload.status)
      assert_equal("Stuck processing for more than 4 hours", stuck.error)
      assert_equal("processing", recent.reload.status)
      assert_equal("active", finished.reload.status)
    end
  end

  context "#process_upload!" do
    should "show a readable error when a ugoira can't be built from its frames" do
      uma = create(:upload_media_asset, status: "pending", source_url: "https://i.pximg.net/img-zip-ugoira/img/2014/10/03/18/10/20/1_ugoira1920x1080.zip?original")

      Source::Extractor::Pixiv.any_instance.stubs(:ugoira_file).raises(MediaFile::Image::TimeoutError, "Image took too long to process")
      uma.process_upload!
      assert_equal("failed", uma.status)
      assert_equal("Image took too long to process", uma.error)

      Source::Extractor::Pixiv.any_instance.stubs(:ugoira_file).raises(Danbooru::Archive::Error, "timed out")
      uma.process_upload!
      assert_equal("File couldn't be processed", uma.error)
    end
  end

  context "#canonical_url" do
    should "be the image URL when it can be converted to a page URL" do
      image_url = "https://i.pximg.net/img-original/img/2014/10/03/18/10/20/46324488_p0.png"
      uma = build(:upload_media_asset, source_url: image_url, page_url: "https://www.pixiv.net/artworks/46324488")

      assert_equal(image_url, uma.canonical_url)
    end

    should "be the extractor's page URL when the image URL can't be converted to a page URL" do
      uma = build(:upload_media_asset, source_url: "https://pbs.twimg.com/media/DCdZ_FhUIAAYKFN.jpg:orig", page_url: "https://twitter.com/noizave/status/875768175136317440")

      assert_equal("https://x.com/noizave/status/875768175136317440", uma.canonical_url)
    end

    should "be the given page URL when the extractor can't find one" do
      uma = build(:upload_media_asset, source_url: "https://example.com/image.jpg", page_url: "https://example.com/post/1")

      assert_equal("https://example.com/post/1", uma.canonical_url)
    end

    should "be the file name for file uploads" do
      assert_equal("file://test.jpg", build(:upload_media_asset, source_url: "file://test.jpg").canonical_url)
    end

    should "be the image URL when there's no page URL" do
      assert_equal("https://example.com/image.jpg", build(:upload_media_asset, source_url: "https://example.com/image.jpg").canonical_url)
    end
  end

  context "#image_sample?" do
    should "be true only for sample images" do
      assert_equal(true, build(:upload_media_asset, source_url: "https://i.pximg.net/img-master/img/2014/10/03/18/10/20/46324488_p0_master1200.jpg").image_sample?)
      assert_equal(false, build(:upload_media_asset, source_url: "https://i.pximg.net/img-original/img/2014/10/03/18/10/20/46324488_p0.png").image_sample?)
    end
  end

  context "when an upload has several files" do
    setup do
      @upload = create(:upload, status: "processing")
      @uma1 = create(:upload_media_asset, upload: @upload, status: "processing")
      @uma2 = create(:upload_media_asset, upload: @upload, status: "processing")
    end

    should "keep processing the upload until every file is finished" do
      @uma1.update!(status: "active")

      assert_equal("processing", @upload.reload.status)
    end

    should "complete the upload when the files were loaded before either was finished" do
      stale_uma1 = UploadMediaAsset.find(@uma1.id)
      stale_uma2 = UploadMediaAsset.find(@uma2.id)
      stale_uma1.upload.upload_media_assets.load
      stale_uma2.upload.upload_media_assets.load

      stale_uma1.update!(status: "active")
      assert_equal("processing", @upload.reload.status)

      stale_uma2.update!(status: "active")
      assert_equal("completed", @upload.reload.status)
    end

    should "complete the upload when only some files failed" do
      @uma1.update!(status: "active")
      @uma2.reload.update!(status: "failed", error: "File is not an image or video")

      assert_equal("completed", @upload.reload.status)
      assert_nil(@upload.error)
    end

    should "fail the upload with the error when all files failed for the same reason" do
      @uma1.update!(status: "failed", error: "File is not an image or video")
      @uma2.reload.update!(status: "failed", error: "File is not an image or video")

      assert_equal("error", @upload.reload.status)
      assert_equal("File is not an image or video", @upload.error)
    end

    should "fail the upload with the first error when all files failed for different reasons" do
      @uma1.update!(status: "failed", error: "File is not an image or video")
      @uma2.reload.update!(status: "failed", error: "File is corrupt")

      assert_equal("error", @upload.reload.status)
      assert_equal("File is not an image or video (and 1 other error)", @upload.error)
    end

    should "count each different error once when all files failed" do
      uma3 = create(:upload_media_asset, upload: @upload, status: "processing")
      uma4 = create(:upload_media_asset, upload: @upload, status: "processing")

      @uma1.update!(status: "failed", error: "File is not an image or video")
      @uma2.reload.update!(status: "failed", error: "File is corrupt")
      uma3.reload.update!(status: "failed", error: "File is corrupt")
      uma4.reload.update!(status: "failed", error: "Flash files are not supported")

      assert_equal("File is not an image or video (and 2 other errors)", @upload.reload.error)
    end
  end
end
