require "test_helper"

class UploadPostComponentTest < ViewComponent::TestCase
  include Rails.application.routes.url_helpers

  def render_upload_post_component(upload_media_asset, post: nil, current_user: upload_media_asset.user, **options)
    post ||= build(:post, media_asset: upload_media_asset.media_asset, artist_commentary: build(:artist_commentary))

    render_inline(UploadPostComponent.new(upload_media_asset:, post:, current_user:, **options))
  end

  context "The UploadPostComponent" do
    should "render the loading state" do
      upload_media_asset = create(:upload_media_asset, status: "processing")

      render_upload_post_component(upload_media_asset)

      assert_text("Processing")
    end

    should "render the failed state" do
      upload_media_asset = create(:upload_media_asset, status: "failed", error: "Not an image")

      render_upload_post_component(upload_media_asset)

      assert_text("Error: Not an image.")
    end

    should "show the file info when the media asset isn't active" do
      media_asset = create(:media_asset, status: "failed", file_ext: "jpg", image_width: 640, image_height: 480)
      upload = create(:completed_source_upload, upload_media_assets: [build(:upload_media_asset, media_asset: media_asset, status: "active")])

      render_upload_post_component(upload.upload_media_assets.first, post: Post.new_from_upload(upload.upload_media_assets.first))

      assert_link(text: /\.jpg, 640x480/, href: media_asset_path(media_asset))
    end

    should "dock the edit panel automatically at the default width by default" do
      render_upload_post_component(create(:completed_source_upload).upload_media_assets.first)

      assert_css(".upload-container[data-dock='auto'][data-edit-container-width='480']")
    end

    should "use the saved position and width of the edit panel" do
      upload_media_asset = create(:completed_source_upload).upload_media_assets.first
      render_upload_post_component(upload_media_asset, upload_edit_panel_dock: "left".to_json, upload_edit_container_width: "600")

      assert_css(".upload-container[data-dock='left'][data-edit-container-width='600']")
    end

    should "ignore an invalid position and width of the edit panel" do
      upload_media_asset = create(:completed_source_upload).upload_media_assets.first
      render_upload_post_component(upload_media_asset, upload_edit_panel_dock: "top".to_json, upload_edit_container_width: "wide")

      assert_css(".upload-container[data-dock='auto'][data-edit-container-width='480']")
    end

    should "not let the edit panel be narrower than the minimum width" do
      render_upload_post_component(create(:completed_source_upload).upload_media_assets.first, upload_edit_container_width: "10")

      assert_css(".upload-container[data-edit-container-width='180']")
    end

    should "show the upload limit to members" do
      render_upload_post_component(create(:completed_source_upload).upload_media_assets.first, current_user: create(:user))

      assert_css("#upload-limit")
      assert_no_field("Upload for approval")
    end

    should "let contributors upload for approval instead of showing the upload limit" do
      render_upload_post_component(create(:completed_source_upload).upload_media_assets.first, current_user: create(:contributor_user))

      assert_no_css("#upload-limit")
      assert_field("Upload for approval")
    end

    should "link to the upload rules for users with less than 10 uploads" do
      upload_media_asset = create(:completed_source_upload).upload_media_assets.first

      render_upload_post_component(upload_media_asset, current_user: create(:user, post_upload_count: 9))
      assert_text("Read the upload rules before uploading.")

      render_upload_post_component(upload_media_asset, current_user: create(:user, post_upload_count: 10))
      assert_no_text("Read the upload rules before uploading.")
    end

    should "mark the help tab when the upload notice changed after the user's last upload" do
      upload_media_asset = create(:completed_source_upload).upload_media_assets.first
      user = create(:user)
      create(:post, uploader: user, created_at: 1.day.ago)
      wiki_page = create(:wiki_page, title: "help:upload_notice", updated_at: 2.days.ago)

      render_upload_post_component(upload_media_asset, current_user: user)
      assert_no_css(".help-tab .exclamation-icon")

      wiki_page.update_columns(updated_at: 1.hour.ago) # rubocop:disable Rails/SkipsModelValidations
      render_upload_post_component(upload_media_asset, current_user: user)
      assert_css(".help-tab .exclamation-icon")
    end

    should "not show the upload help notice if its wiki page is deleted" do
      upload = create(:completed_file_upload)
      create(:wiki_page, title: "help:upload_notice", body: "Read the upload rules.", is_deleted: true, created_at: 1.day.ago)

      render_upload_post_component(upload.upload_media_assets.first)

      assert_no_text("Read the upload rules.")
      assert_no_css(".edit-notice", visible: :all)
      assert_no_css(".help-tab .exclamation-icon", visible: :all)
    end

    should "show a non-web source warning for file uploads" do
      upload = create(:completed_file_upload)

      render_upload_post_component(upload.upload_media_assets.first)

      assert_css(".upload-warning-badges .upload-no-source-warning")
      assert_css(".upload-warning-details .upload-no-source-warning")
    end

    should "show an image sample warning for image samples" do
      create(:wiki_page, title: "pixiv_sample")
      upload = create(:completed_source_upload, upload_media_assets: [build(:upload_media_asset, source_url: "https://i.pximg.net/img-master/img/2014/10/03/18/10/20/46324488_p0_master1200.jpg", status: "active")])

      render_upload_post_component(upload.upload_media_assets.first)

      assert_css(".upload-warning-badges .upload-sample-warning")
      assert_css(".upload-warning-details .upload-sample-warning")
      assert_css(".upload-warning-details .upload-sample-warning a[href='#{wiki_page_path("pixiv_sample")}']")
    end

    should "show a bad source warning for bad source uploads" do
      create(:wiki_page, title: "bad_twitter_link")
      upload = create(:completed_source_upload, upload_media_assets: [build(:upload_media_asset, source_url: "https://pbs.twimg.com/media/FQjQA1mVgAMcHLv.jpg:orig", status: "active")])

      render_upload_post_component(upload.upload_media_assets.first)

      assert_css(".upload-warning-badges .upload-bad-source-warning")
      assert_css(".upload-warning-details .upload-bad-source-warning")
      assert_css(".upload-warning-details .upload-bad-source-warning a[href='#{wiki_page_path("bad_twitter_link")}']")
    end

    should "link to the general wikis when the site doesn't have its own sample or bad link wiki" do
      upload = create(:completed_source_upload, upload_media_assets: [build(:upload_media_asset, source_url: "https://i.pximg.net/img-master/img/2014/10/03/18/10/20/46324488_p0_master1200.jpg", status: "active")])
      render_upload_post_component(upload.upload_media_assets.first)
      assert_css(".upload-warning-details .upload-sample-warning a[href='#{wiki_page_path("image_sample")}']")

      upload = create(:completed_source_upload, upload_media_assets: [build(:upload_media_asset, source_url: "https://pbs.twimg.com/media/FQjQA1mVgAMcHLv.jpg:orig", status: "active")])
      render_upload_post_component(upload.upload_media_assets.first)
      assert_css(".upload-warning-details .upload-bad-source-warning a[href='#{wiki_page_path("bad_link")}']")
    end

    should "not show a bad source warning for image URLs from sites without an extractor" do
      upload = create(:completed_source_upload, upload_media_assets: [build(:upload_media_asset, source_url: "https://kitztqqrsr.hath.network/om/118110641/05c19376ef2e1a56e8b5dbbe97209ca11880c946-4635509-2378-3375-png/x/0/3dtbckd27vd3zu1x8w1/kitikuourance_shokaibon_139.png", status: "active")])

      render_upload_post_component(upload.upload_media_assets.first)

      assert_no_css(".upload-bad-source-warning")
    end

    should "show an ai-generated warning for ai-generated files" do
      media_asset = build(:media_asset, file_ext: "png", media_metadata: build(:media_metadata, metadata: { "PNG:Software" => "NovelAI" }))
      upload = create(:completed_file_upload, upload_media_assets: [build(:upload_media_asset, media_asset: media_asset, status: "active")])

      render_upload_post_component(upload.upload_media_assets.first)

      assert_css(".upload-warning-badges .upload-ai-warning")
      assert_css(".upload-warning-details .upload-ai-warning")
    end

    should "show a duplicate warning for a single pixel-perfect duplicate" do
      upload = create(:completed_source_upload)
      create(:post, media_asset: build(:media_asset, pixel_hash: upload.media_assets.first.pixel_hash))

      render_upload_post_component(upload.upload_media_assets.first)

      assert_css(".upload-warning-badges .upload-pixel-perfect-duplicate-warning")
      assert_css(".upload-warning-details .upload-pixel-perfect-duplicate-warning")
    end

    should "show a duplicate warning for multiple pixel-perfect duplicates" do
      upload = create(:completed_source_upload)
      create(:post, media_asset: build(:media_asset, pixel_hash: upload.media_assets.first.pixel_hash))
      create(:post, media_asset: build(:media_asset, pixel_hash: upload.media_assets.first.pixel_hash))

      render_upload_post_component(upload.upload_media_assets.first)

      assert_css(".upload-warning-badges .upload-pixel-perfect-duplicate-warning")
      assert_css(".upload-warning-details .upload-pixel-perfect-duplicate-warning")
    end
  end
end
