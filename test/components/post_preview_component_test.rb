require "test_helper"

class PostPreviewComponentTest < ViewComponent::TestCase
  include Rails.application.routes.url_helpers

  def render_preview(post, **options)
    render_inline(PostPreviewComponent.new(post: post, **options))
  end

  context "The PostPreviewComponent" do
    context "for a post visible to the current user" do
      should "render" do
        @post = create(:post)
        node = render_preview(@post, current_user: User.anonymous)

        assert_equal(post_path(@post), node.css("article a").attr("href").value)
        assert_equal(@post.media_asset.variant("180x180").file_url, node.css("article img").attr("src").value)
      end
    end

    context "for a post in a tag search" do
      should "include the search in the link" do
        @post = create(:post)
        node = render_preview(@post, current_user: User.anonymous, tags: "fate/stay_night rating:s a&b=c +d 東方")

        assert_equal("/posts/#{@post.id}?q=fate%2Fstay_night+rating%3As+a%26b%3Dc+%2Bd+%E6%9D%B1%E6%96%B9", node.css("article a").attr("href").value)
      end

      should "not include blank searches or searches over 1000 characters in the link" do
        @post = create(:post)
        blank = render_preview(@post, current_user: User.anonymous, tags: " ")
        long = render_preview(@post, current_user: User.anonymous, tags: "a" * 1001)

        assert_equal("/posts/#{@post.id}", blank.css("article a").attr("href").value)
        assert_equal("/posts/#{@post.id}", long.css("article a").attr("href").value)
      end
    end

    context "with a link target that isn't a post" do
      should "link to the link target" do
        @post = create(:post)
        @pool = as(create(:user)) { create(:pool, post_ids: [@post.id]) }
        node = render_preview(@post, current_user: User.anonymous, link_target: @pool, tags: "touhou")

        assert_equal("/pools/#{@pool.id}?q=touhou", node.css("article a").attr("href").value)
      end
    end

    context "for a video post" do
      should "render" do
        @post = create(:post_with_file, filename: "webm/test-512x512.webm").reload
        node = render_preview(@post, current_user: User.anonymous)

        assert_equal(post_path(@post), node.css("article a").attr("href").value)
        assert_equal(@post.media_asset.variant("180x180").file_url, node.css("article img").attr("src").value)
        assert_equal("0:01", node.css("article .post-duration").text.strip)
      end
    end

    context "for a video post with sound" do
      should "render" do
        @post = create(:post_with_file, tag_string: "sound", filename: "mp4/test-audio.mp4").reload
        node = render_preview(@post, current_user: User.anonymous)

        assert_equal(post_path(@post), node.css("article a").attr("href").value)
        assert_equal(@post.media_asset.variant("180x180").file_url, node.css("article img").attr("src").value)
        assert(node.css("article .volume-high-icon").present?)
      end
    end

    context "for a post with children" do
      should "only have a child border if one of the children isn't deleted" do
        @post = create(:post)
        create(:post, parent: @post, is_deleted: true)
        node = as(User.anonymous) { render_preview(@post.reload, current_user: User.anonymous) }
        assert_equal(0, node.css("article.post-status-has-children").size)

        create(:post, parent: @post)
        node = as(User.anonymous) { render_preview(@post.reload, current_user: User.anonymous) }
        assert_equal(1, node.css("article.post-status-has-children").size)
      end
    end

    context "for a post with restricted tags" do
      setup do
        @post = create(:post, tag_string: "touhou")
      end

      should "be visible to Gold users" do
        @post.stubs(:levelblocked?).returns(false)
        node = render_preview(@post, current_user: create(:gold_user))

        assert_equal(post_path(@post), node.css("article a").attr("href").value)
        assert_equal(@post.media_asset.variant("180x180").file_url, node.css("article img").attr("src").value)
      end

      should "not be visible to Members" do
        @post.stubs(:levelblocked?).returns(true)
        node = render_preview(@post, current_user: create(:user))
        assert_equal("", node.to_s)
      end
    end

    context "for a banned post" do
      setup do
        @post = create(:post, is_banned: true)
      end

      should "only be visible to approvers" do
        node = render_preview(@post, current_user: create(:approver))

        assert_equal(post_path(@post), node.css("article a").attr("href").value)
        assert_equal(@post.media_asset.variant("180x180").file_url, node.css("article img").attr("src").value)
      end

      should "not be visible to Gold users" do
        node = render_preview(@post, current_user: create(:gold_user))

        assert_equal("", node.to_s)
      end

      should "not be visible to Members" do
        node = render_preview(@post, current_user: create(:user))
        assert_equal("", node.to_s)
      end
    end

    context "for a banned paid reward" do
      setup do
        @post = create(:post, tag_string: "paid_reward", is_banned: true)
      end

      should "be visible to Approver users" do
        node = render_preview(@post, current_user: create(:approver))

        assert_equal(post_path(@post), node.css("article a").attr("href").value)
        assert_equal(@post.media_asset.variant("180x180").file_url, node.css("article img").attr("src").value)
      end

      should "not be visible to Gold users" do
        node = render_preview(@post, current_user: create(:gold_user))
        assert_equal("", node.to_s)
      end
    end

    context "for a non-safe post" do
      setup do
        @post = create(:post, rating: "q")
      end

      should "be visible to users with safe mode off" do
        node = render_preview(@post, current_user: User.anonymous)

        assert_equal(post_path(@post), node.css("article a").attr("href").value)
        assert_equal(@post.media_asset.variant("180x180").file_url, node.css("article img").attr("src").value)
      end

      should "not be visible to users with safe mode on" do
        CurrentUser.stubs(:safe_mode?).returns(true)
        node = render_preview(@post, current_user: User.anonymous)

        assert_equal("", node.to_s)
      end
    end

    context "for a deleted post" do
      setup do
        @post = create(:deleted_post)
      end

      should "be visible when the show_deleted flag is set" do
        node = render_preview(@post, current_user: User.anonymous, show_deleted: true)

        assert_equal(post_path(@post), node.css("article a").attr("href").value)
        assert_equal(@post.media_asset.variant("180x180").file_url, node.css("article img").attr("src").value)
      end

      should "not be visible to users normally" do
        node = render_preview(@post, current_user: User.anonymous)

        assert_equal("", node.to_s)
      end
    end

    context "for a flash post" do
      should "render the flash placeholder image" do
        @post = create(:post, media_asset: build(:media_asset, file_ext: "swf"))
        node = render_preview(@post, current_user: User.anonymous)

        assert_equal("/images/flash-preview.png", node.css("article img").attr("src").value)
      end
    end

    context "with a thumbnail size" do
      setup do
        @post = create(:post)
      end

      should "use the 180x180 thumbnail for small sizes" do
        node = render_preview(@post, current_user: User.anonymous, size: "150")

        assert_css("article.post-preview-150")
        assert_equal(@post.media_asset.variant("180x180").file_url, node.css("article img").attr("src").value)
        assert_equal("image/jpeg", node.css("article source").attr("type").value)
      end

      should "use the 360x360 thumbnail for medium sizes" do
        node = render_preview(@post, current_user: User.anonymous, size: "225w")
        assert_equal(@post.media_asset.variant("360x360").file_url, node.css("article img").attr("src").value)

        node = render_preview(@post, current_user: User.anonymous, size: "270")
        assert_equal(@post.media_asset.variant("360x360").file_url, node.css("article img").attr("src").value)

        node = render_preview(@post, current_user: User.anonymous, size: "360")
        assert_equal(@post.media_asset.variant("360x360").file_url, node.css("article img").attr("src").value)
        assert_equal("image/webp", node.css("article source").attr("type").value)
      end

      should "use the 720x720 thumbnail for large sizes" do
        node = render_preview(@post, current_user: User.anonymous, size: "720")

        assert_equal(@post.media_asset.variant("720x720").file_url, node.css("article img").attr("src").value)
        assert_no_css("article source", visible: :all)
      end

      should "use the 180x180 thumbnail for unknown sizes" do
        node = render_preview(@post, current_user: User.anonymous, size: "9999")

        assert_equal(@post.media_asset.variant("180x180").file_url, node.css("article img").attr("src").value)
      end
    end

    context "for a user in data saver mode" do
      should "not offer higher quality thumbnails" do
        @post = create(:post)

        render_preview(@post, current_user: User.anonymous, save_data: false)
        assert_css("article source", visible: :all)

        render_preview(@post, current_user: User.anonymous, save_data: true)
        assert_no_css("article source", visible: :all)
      end
    end
  end
end
