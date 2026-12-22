require "test_helper"

class UpdatePrivateImagesJobTest < ActiveJob::TestCase
  PURGE_URL = "https://api.cloudflare.com/client/v4/zones/123/purge_cache"

  def marker_exists?(asset)
    File.exist?(File.join(Danbooru.config.storage_manager.base_dir, "private", asset.md5[0..1], asset.md5[2..3], "#{asset.md5}.private"))
  end

  # Run the job half an hour after the last time, like the cron job does.
  def run_job
    travel(30.minutes)
    DanbooruMaintenance.half_hourly
    GoodJob.perform_inline
  end

  context "UpdatePrivateImagesJob" do
    setup do
      UpdatePrivateImagesJob.stubs(:queue_adapter).returns(GoodJob::Adapter.new(execution_mode: :external))
      Danbooru.config.stubs(:private_image_key).returns("secret")
      Danbooru.config.stubs(:cloudflare_api_token).returns("token")
      Danbooru.config.stubs(:cloudflare_zone).returns("123")

      @approver = create(:approver)
      @asset = create(:media_asset)
      @post = create(:post, md5: @asset.md5, media_asset: @asset)
      @purge = stub_request(:delete, PURGE_URL).with(body: { files: @asset.variants.map(&:file_url) })
    end

    should "update images that changed in the last few days on the first run" do
      unbanned_asset = create(:media_asset)
      unbanned_post = create(:post, md5: unbanned_asset.md5, media_asset: unbanned_asset)
      unbanned_post.ban!(@approver)
      stub_request(:delete, PURGE_URL)
      PrivateImageMarker.update!([unbanned_asset.md5])

      travel(1.week)
      @post.ban!(@approver)
      unbanned_post.unban!(@approver)
      travel(1.day)
      run_job

      assert_equal(true, marker_exists?(@asset))
      assert_equal(false, marker_exists?(unbanned_asset))
    end

    should "mark images as private after a ban, and public after an unban" do
      run_job
      assert_equal(false, marker_exists?(@asset))

      @post.ban!(@approver)
      run_job
      assert_equal(true, marker_exists?(@asset))

      @post.unban!(@approver)
      run_job
      assert_equal(false, marker_exists?(@asset))
      assert_requested(@purge, times: 2)
    end

    should "not purge images that didn't change or new uploads" do
      @post.ban!(@approver)
      run_job
      create(:post)
      run_job

      assert_requested(:delete, PURGE_URL, times: 1)
    end

    should "update the same images again if the last run failed" do
      run_job
      @purge.to_return({ status: 429 }, { status: 200 })
      @post.ban!(@approver)
      assert_raises(PrivateImageMarker::Error) { run_job }

      travel(2.hours)
      run_job

      assert_equal(true, marker_exists?(@asset))
      assert_requested(@purge, times: 2)
    end

    should "remove the marker after the post is expunged" do
      @post.ban!(@approver)
      run_job
      MediaAsset::Variant.any_instance.stubs(:trash_file!)
      @post.expunge!(create(:admin_user))
      run_job

      assert_equal(false, marker_exists?(@asset))
    end

    should "not run if private images aren't enabled" do
      Danbooru.config.stubs(:private_image_key).returns(nil)
      @post.ban!(@approver)
      run_job

      assert_equal(false, marker_exists?(@asset))
    end
  end
end
