require "test_helper"

class MediaAssetComponentTest < ViewComponent::TestCase
  def render_component(media_asset, current_user: create(:user), **options)
    render_inline(MediaAssetComponent.new(media_asset: media_asset, current_user: current_user, **options))
  end

  context "The MediaAssetComponent" do
    context "for an image" do
      should "render the image" do
        media_asset = create(:media_asset, file_ext: "jpg")
        node = render_component(media_asset)

        assert_equal(media_asset.variant(:original).file_url, node.css(".media-asset-component img").attr("src").value)
      end
    end

    context "for a video" do
      should "render the video" do
        media_asset = create(:media_asset, file_ext: "mp4", duration: 30)
        node = render_component(media_asset)

        assert_equal(media_asset.variant(:original).file_url, node.css(".media-asset-component video").attr("src").value)
      end
    end

    context "for a video with a sample" do
      setup do
        @media_asset = create(:media_asset, file: MediaFile.open("test/files/ugoira/ugoira-95239241-danbooru.zip"))
      end

      should "play the original by default for users who view original images" do
        render_component(@media_asset, current_user: create(:user, default_image_size: "original"))
        assert_css(".video-component[data-quality='original']")
      end

      should "play the sample by default for users who view samples" do
        render_component(@media_asset, current_user: create(:user, default_image_size: "large"))
        assert_css(".video-component[data-quality='sample']")
      end
    end

    context "for a ugoira" do
      should "render the ugoira" do
        media_asset = create(:media_asset, file: MediaFile.open("test/files/ugoira/ugoira-95239241-danbooru.zip"))
        node = render_component(media_asset)

        assert_equal(media_asset.variant(:sample).file_url, node.css(".media-asset-component video").attr("src").value)
      end
    end

    context "for a flash file" do
      should "render the flash" do
        media_asset = create(:media_asset, file_ext: "swf")
        node = render_component(media_asset)

        iframe = node.css(".media-asset-component iframe.flash-player")
        assert_includes(iframe.attr("srcdoc").value, media_asset.variant(:original).file_url)
        assert_equal("allow-scripts", iframe.attr("sandbox").value)
      end
    end

    context "for a removed asset" do
      should "show that the image is deleted" do
        media_asset = create(:media_asset, status: :deleted)
        render_component(media_asset)

        assert_text("Image deleted.")
      end
    end

    context "for a processing asset" do
      should "render a spinner" do
        media_asset = create(:media_asset, status: :processing)
        render_component(media_asset)

        assert_css(".media-asset-component .animate-spin")
      end
    end

    context "for a failed asset" do
      should "show that the upload failed" do
        media_asset = create(:media_asset, status: :failed)
        render_component(media_asset)

        assert_text("Upload failed.")
      end
    end

    context "for an unavailable asset" do
      should "show that the image is unavailable" do
        media_asset = create(:media_asset)
        MediaAssetPolicy.any_instance.stubs(:can_see_image?).returns(false)
        render_component(media_asset)

        assert_text("Image unavailable.")
      end
    end
  end
end
