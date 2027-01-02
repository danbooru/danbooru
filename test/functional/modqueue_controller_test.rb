require "test_helper"

class ModqueueControllerTest < ActionDispatch::IntegrationTest
  context "The modqueue controller" do
    setup do
      @admin = create(:admin_user)
      @user = create(:user)
    end

    context "index action" do
      should "show pending posts" do
        create(:pending_post)
        get_auth modqueue_index_path, @admin

        assert_response :success
        assert_select ".mod-queue-preview", count: 1
      end

      should "render for approvers" do
        get_auth modqueue_index_path, create(:approver)

        assert_response :success
        assert_select "h1", text: "Moderation Queue"
      end

      should "not render for members" do
        get_auth modqueue_index_path, @user
        assert_response 403
      end

      should "not render for contributors" do
        get_auth modqueue_index_path, create(:contributor_user)
        assert_response 403
      end

      should "render in list mode" do
        create(:pending_post)
        get_auth modqueue_index_path(mode: "list"), @admin

        assert_response :success
        assert_select ".post-gallery", count: 0
        assert_select "a[title=Gallery]"
      end

      should "show disapproval messages, flags, appeals, and pools in list mode" do
        approver = create(:approver)
        pending_post = create(:pending_post)
        flagged_post = create(:post)
        appealed_post = create(:post, is_deleted: true)
        create(:post_disapproval, post: pending_post, user: approver, reason: "disinterest", message: "bad [b]anatomy[/b]")
        create(:post_disapproval, post: pending_post, reason: "disinterest", message: "")
        create(:post_flag, post: flagged_post, reason: "duplicate image")
        create(:post_appeal, post: appealed_post, reason: "good art")
        as(approver) { create(:pool, name: "test_pool", post_ids: [pending_post.id]) }

        get_auth modqueue_index_path(mode: "list"), @admin

        assert_response :success
        assert_select "#post_#{pending_post.id} .post-disapproval-reason", count: 1, text: /bad anatomy/
        assert_select "#post_#{pending_post.id} .post-disapproval-reason strong", text: "anatomy"
        assert_select "#post_#{pending_post.id}", text: /test pool/
        assert_select "#post_#{flagged_post.id}", text: /duplicate image/
        assert_select "#post_#{appealed_post.id}", text: /good art/
      end

      should "count the posts for each status, reason, rating, uploader, and tag in the sidebar" do
        uploader = create(:user)
        tag = create(:tag, name: "touhou", category: Tag.categories.copyright)
        posts = create_list(:pending_post, 2, uploader: uploader, rating: "s", tag_string: "touhou")
        create(:post_flag, post: create(:post, rating: "e"))
        posts.each { |post| create(:post_disapproval, post: post, reason: "poor_quality") }

        get_auth modqueue_index_path, @admin
        assert_response :success

        assert_select "#sidebar li", text: /status:pending\s+2/
        assert_select "#sidebar li", text: /status:flagged\s+1/
        assert_select "#sidebar li", text: /status:appealed\s+0/
        assert_select "#sidebar li", text: /disapproved:poor_quality\s+2/
        assert_select "#sidebar li", text: /rating:sensitive\s+2/
        assert_select "#sidebar li", text: /rating:explicit\s+1/
        assert_select "#sidebar li", text: /#{uploader.pretty_name}\s+2/
        assert_select "#sidebar li", text: /#{tag.pretty_name}\s+2/
      end

      should "count the posts on every page in the sidebar" do
        create_list(:pending_post, 3)

        get_auth modqueue_index_path(limit: 1), create(:approver)

        assert_response :success
        assert_select ".mod-queue-preview", count: 1
        assert_select "#sidebar li", text: /status:pending\s+3/
      end

      should "show problems with a post under its thumbnail" do
        bad_post = create(:pending_post, source: "", tag_string: "bad_source")
        create(:post_disapproval, post: bad_post, reason: "poor_quality")
        good_post = create(:pending_post, source: "https://example.com")

        get_auth modqueue_index_path, @admin
        assert_response :success
        assert_select "#post_#{bad_post.id} span", text: "Poor Quality: 1"
        assert_select "#post_#{bad_post.id} span", text: "Bad Source"
        assert_select "#post_#{bad_post.id} span", text: "No Source"
        assert_select "#post_#{good_post.id} span", text: /Poor Quality|Bad Source|No Source/, count: 0
      end

      should "only show the names of disapprovers to users who can see them" do
        disapproval = create(:post_disapproval, post: create(:pending_post), message: "bad anatomy")

        get_auth modqueue_index_path(mode: "list"), create(:approver)
        assert_response :success
        assert_select ".post-disapproval-reason", text: /bad anatomy/
        assert_select ".post-disapproval-reason a.user", count: 0

        get_auth modqueue_index_path(mode: "list"), @admin
        assert_select ".post-disapproval-reason a.user", text: disapproval.user.name
      end

      should "render in list mode when there are no posts" do
        get_auth modqueue_index_path(mode: "list"), @admin

        assert_response :success
      end

      should "fall back to gallery mode for an unknown mode" do
        create(:pending_post)
        get_auth modqueue_index_path(mode: "foo"), @admin

        assert_response :success
        assert_select ".post-gallery .mod-queue-preview"
      end

      should "fall back to gallery mode for a mode that isn't a string" do
        create(:pending_post)
        get_auth modqueue_index_path(mode: ["list"]), @admin

        assert_response :success
        assert_select ".post-gallery .mod-queue-preview"
      end

      should "escape quotes and backslashes in the source search link" do
        create(:pending_post, source: 'a "b" c\\')
        get_auth modqueue_index_path, @admin

        assert_response :success
        assert_select "a[href=?]", posts_path(tags: 'source:"a \"b\" c\\\\"')
      end

      should "use the size URL param" do
        create(:pending_post)
        get_auth modqueue_index_path(size: 225), @admin

        assert_response :success
        assert_select ".post-preview-225"
        assert_select ".post-votes"
      end

      should "use the size cookie" do
        create(:pending_post)
        cookies[:post_preview_size] = "225"
        get_auth modqueue_index_path, @admin

        assert_response :success
        assert_select ".post-preview-225"
      end

      should "render for a json response" do
        create(:pending_post)
        get_auth modqueue_index_path, @admin, as: :json

        assert_response :success
        assert_equal([true], response.parsed_body.pluck("is_pending").uniq)
      end

      should "support the only= URL param" do
        @post = create(:pending_post)
        get_auth modqueue_index_path(only: "rating"), @admin, as: :json

        assert_response :success
        assert_equal([{ "rating" => @post.rating }], response.parsed_body)
      end

      should "support searching by post attributes" do
        member_post = create(:pending_post, uploader: create(:member_user))
        create(:pending_post, uploader: create(:builder_user))

        get_auth modqueue_index_path(search: { uploader: { level: User::Levels::MEMBER }}), @admin, as: :json

        assert_response :success
        assert_equal([member_post.id], response.parsed_body.pluck("id"))
      end

      should "support searching by post attributes when ordering by disapprovals" do
        member_post = create(:pending_post, uploader: create(:member_user))
        create(:pending_post, uploader: create(:builder_user))

        get_auth modqueue_index_path(search: { uploader: { level: User::Levels::MEMBER }, order: "disapprovals" }), @admin, as: :json

        assert_response :success
        assert_equal([member_post.id], response.parsed_body.pluck("id"))
      end

      should "support searching by tags and seen posts" do
        post = create(:pending_post, tag_string: "foo")
        create(:pending_post, tag_string: "bar")

        get_auth modqueue_index_path(format: :json, search: { tags: "foo" }), @admin
        assert_equal([post.id], response.parsed_body.pluck("id"))

        get_auth modqueue_index_path(format: :json, search: { modqueue: "seen" }), @admin
        assert_equal([], response.parsed_body)
      end

      should "order posts correctly when searching for tags" do
        post1 = create(:pending_post, tag_string: "touhou", score: 5)
        post2 = create(:pending_post, tag_string: "touhou", score: 10)
        post3 = create(:pending_post, tag_string: "touhou", score: 15)

        get_auth modqueue_index_path(search: { tags: "touhou", order: "score_asc" }), @admin, as: :json

        assert_response :success
        assert_equal([post1.id, post2.id, post3.id], response.parsed_body.pluck("id"))
      end

      should "support searching for tags that count disapprovals or comments" do
        post1 = create(:pending_post)
        post2 = create(:pending_post)
        post3 = create(:pending_post)
        create(:post_disapproval, post: post1)
        create_list(:post_disapproval, 2, post: post2)
        create(:comment, post: post1)
        create(:comment, post: post2)

        get_auth modqueue_index_path(search: { tags: "order:disapproval_count", order: "modqueue" }), @admin
        assert_response :success
        assert_equal([post3, post2, post1].map { it.id.to_s }, css_select(".mod-queue-preview").pluck("data-id"))

        get_auth modqueue_index_path(search: { tags: "disapproval_count:>0", order: "score" }), @admin, as: :json
        assert_response :success
        assert_equal([post2.id, post1.id], response.parsed_body.pluck("id"))

        get_auth modqueue_index_path(search: { tags: "comment_count:>0", order: "disapprovals_asc" }), @admin, as: :json
        assert_response :success
        assert_equal([post1.id, post2.id], response.parsed_body.pluck("id"))

        get_auth modqueue_index_path(search: { tags: "comment_count:>0 width:>0", order: "disapprovals" }), @admin, as: :json
        assert_response :success
        assert_equal([post2.id, post1.id], response.parsed_body.pluck("id"))
      end

      should "filter negated tags correctly" do
        post1 = create(:post, tag_string: "touhou")
        post2 = create(:pending_post, tag_string: "touhou")

        get_auth modqueue_index_path(search: { tags: "-solo" }), @admin, as: :json
        assert_response :success
        assert_equal([post2.id], response.parsed_body.pluck("id"))

        get_auth modqueue_index_path(search: { tags: "touhou -solo" }), @admin, as: :json
        assert_response :success
        assert_equal([post2.id], response.parsed_body.pluck("id"))

        get_auth modqueue_index_path(search: { tags: "-touhou" }), @admin, as: :json
        assert_response :success
        assert_equal([], response.parsed_body.pluck("id"))
      end

      should "filter the disapproved:<reason> metatag correctly" do
        post1 = create(:pending_post)
        post2 = create(:deleted_post)
        create(:post_disapproval, post: post2, reason: "poor_quality")

        get_auth modqueue_index_path(search: { tags: "disapproved:poor_quality" }), @admin, as: :json
        assert_response :success
        assert_equal([], response.parsed_body.pluck("id"))
      end

      should "include appealed posts in the modqueue" do
        @appeal = create(:post_appeal)
        get_auth modqueue_index_path, @admin

        assert_response :success
        assert_select "#post_#{@appeal.post_id}"
      end

      should "not preserve the page parameter in the sidebar links" do
        create(:pending_post, uploader: @user)
        get_auth modqueue_index_path(page: 2), @admin

        assert_response :success
        assert_select "a[href=?]", modqueue_index_path(search: { tags: "status:pending" })
        assert_select "a[href=?]", modqueue_index_path(search: { tags: "user:#{@user.name}" })
      end

      should "bind the q keyboard shortcut to the search input" do
        get_auth modqueue_index_path, @admin

        assert_response :success
        assert_select "input[type='text'][name='search[tags]'][data-shortcut='q']"
      end

      should "select the current order in the order menu" do
        get_auth modqueue_index_path(search: { order: "score" }), create(:approver)

        assert_response :success
        assert_select "select[name='search[order]'] option[selected]", text: "Score (Highest)", count: 1
      end

      should "only move a rejected post to the Seen tab for the approver who rejected it" do
        disapproval = create(:post_disapproval)
        other_approver = create(:approver)

        get_auth modqueue_index_path, disapproval.user, as: :json
        assert_equal([], response.parsed_body.pluck("id"))

        get_auth modqueue_index_path(search: { modqueue: "seen" }), disapproval.user, as: :json
        assert_equal([disapproval.post_id], response.parsed_body.pluck("id"))

        get_auth modqueue_index_path, other_approver, as: :json
        assert_equal([disapproval.post_id], response.parsed_body.pluck("id"))

        get_auth modqueue_index_path(search: { modqueue: "seen" }), other_approver, as: :json
        assert_equal([], response.parsed_body.pluck("id"))
      end
    end
  end
end
