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

    context "for a post with restricted tags" do
      setup do
        @post = create(:post, tag_string: "touhou")
      end

      should "should be visible to Gold users" do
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

      should "should only be visible to approvers" do
        node = render_preview(@post, current_user: create(:approver))

        assert_equal(post_path(@post), node.css("article a").attr("href").value)
        assert_equal(@post.media_asset.variant("180x180").file_url, node.css("article img").attr("src").value)
      end

      should "should be not visible to Gold users" do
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

      should "should be visible to Approver users" do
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

      should "should be visible to users with safe mode off" do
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

      should "should be visible when the show_deleted flag is set" do
        node = render_preview(@post, current_user: User.anonymous, show_deleted: true)

        assert_equal(post_path(@post), node.css("article a").attr("href").value)
        assert_equal(@post.media_asset.variant("180x180").file_url, node.css("article img").attr("src").value)
      end

      should "not be visible to users normally" do
        node = render_preview(@post, current_user: User.anonymous)

        assert_equal("", node.to_s)
      end
    end

    context "for an appealed post" do
      should "count as deleted for the purpose of posts visible by default" do
        @post = create(:post_appeal).post
        node = render_preview(@post, current_user: User.anonymous)

        assert_equal("", node.to_s)
      end

      should "have the appealed and deleted statuses in its flags for blacklists" do
        @post = create(:post_appeal).post
        node = render_preview(@post, current_user: User.anonymous, show_deleted: true)

        assert_equal("appealed deleted", node.css("article").attr("data-flags").value)
      end
    end

    context "for a deleted and banned post" do
      should "have the deleted and banned statuses in its flags for blacklists" do
        @post = create(:deleted_post, is_banned: true)
        node = render_preview(@post, current_user: create(:moderator_user), show_deleted: true)

        assert_equal("deleted banned", node.css("article").attr("data-flags").value)
      end
    end
  end
end
