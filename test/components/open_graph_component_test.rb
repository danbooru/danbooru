require "test_helper"

class OpenGraphComponentTest < ViewComponent::TestCase
  context "The OpenGraphComponent" do
    should "render og image tags for images" do
      media_asset = create(:media_asset, file_ext: "jpg")
      node = render_inline(OpenGraphComponent.new(media_asset: media_asset, current_user: User.anonymous))

      assert_equal(media_asset.variant(:original).file_url, node.css("meta[property='og:image']").attr("content").value)
      assert_equal("summary_large_image", node.css("meta[name='twitter:card']").attr("content").value)
    end

    should "render og video tags for videos" do
      media_asset = create(:media_asset, file_ext: "mp4", duration: 30)
      node = render_inline(OpenGraphComponent.new(media_asset: media_asset, current_user: User.anonymous))

      assert_equal(media_asset.variant(:"720x720").file_url, node.css("meta[property='og:image']").attr("content").value)
      assert_equal(media_asset.variant(:original).file_url, node.css("meta[property='og:video']").attr("content").value)
      assert_equal(media_asset.mime_type, node.css("meta[property='og:video:type']").attr("content").value)
      assert_equal("summary_large_image", node.css("meta[name='twitter:card']").attr("content").value)
    end

    should "describe videos to search engines, using the date the post was uploaded" do
      media_asset = create(:media_asset, file_ext: "mp4", duration: 29.5, created_at: 2.years.ago)
      post = create(:post, media_asset: media_asset, created_at: 1.year.ago)
      node = render_inline(OpenGraphComponent.new(media_asset: media_asset.reload, current_user: User.anonymous))
      video = JSON.parse(node.css("script[type='application/ld+json']").text)

      assert_equal("VideoObject", video["@type"])
      assert_equal(post.created_at.iso8601, video["uploadDate"])
      assert_equal("PT30S", video["duration"])
      assert_equal(media_asset.variant(:original).file_url, video["contentUrl"])
      assert_equal(media_asset.variant(:"720x720").file_url, video["thumbnailUrl"])
    end

    should "render the video sample for ugoiras" do
      media_asset = create(:media_asset, file: MediaFile.open("test/files/ugoira/ugoira-95239241-danbooru.zip"))
      node = render_inline(OpenGraphComponent.new(media_asset: media_asset, current_user: User.anonymous))

      assert_equal(media_asset.variant(:"720x720").file_url, node.css("meta[property='og:image']").attr("content").value)
      assert_equal(media_asset.variant(:sample).file_url, node.css("meta[property='og:video']").attr("content").value)
    end

    should "use a smaller image for Twitter when the image is over 5MB" do
      media_asset = create(:media_asset, file_ext: "jpg", file_size: 5.megabytes, image_width: 1000, image_height: 1000)
      node = render_inline(OpenGraphComponent.new(media_asset: media_asset, current_user: User.anonymous))

      assert_equal(media_asset.variant(:original).file_url, node.css("meta[property='og:image']").attr("content").value)
      assert_equal(media_asset.variant(:"720x720").file_url, node.css("meta[name='twitter:image']").attr("content").value)
    end

    should "use a smaller image for Twitter when the image is over 4096 pixels wide or tall" do
      wide = create(:media_asset, file_ext: "jpg", image_width: 4097, image_height: 1000)
      node = render_inline(OpenGraphComponent.new(media_asset: wide, current_user: User.anonymous))
      assert_equal(wide.variant(:"720x720").file_url, node.css("meta[name='twitter:image']").attr("content").value)

      tall = create(:media_asset, file_ext: "jpg", image_width: 1000, image_height: 4097)
      node = render_inline(OpenGraphComponent.new(media_asset: tall, current_user: User.anonymous))
      assert_equal(tall.variant(:"720x720").file_url, node.css("meta[name='twitter:image']").attr("content").value)

      small = create(:media_asset, file_ext: "jpg", image_width: 4096, image_height: 4096)
      node = render_inline(OpenGraphComponent.new(media_asset: small, current_user: User.anonymous))
      assert_equal(small.variant(:original).file_url, node.css("meta[name='twitter:image']").attr("content").value)
    end

    should "not render tags when the asset isn't visible" do
      media_asset = create(:media_asset, file_ext: "jpg", status: :deleted)
      render_inline(OpenGraphComponent.new(media_asset: media_asset, current_user: User.anonymous))

      assert_no_css("meta[property='og:image']", visible: :all)
      assert_no_css("meta[property='og:video']", visible: :all)
      assert_no_css("meta[name='twitter:card']", visible: :all)
    end
  end
end
