require "test_helper"

class PostFlagsControllerTest < ActionDispatch::IntegrationTest
  context "The post flags controller" do
    setup do
      @user = create(:user)
      @flagger = create(:gold_user, created_at: 2.weeks.ago)
      @uploader = create(:mod_user, created_at: 2.weeks.ago)
      @mod = create(:mod_user)
      @post = create(:post, uploader: @uploader)
      @post_flag = create(:post_flag, reason: "xxx", post: @post, creator: @flagger)
    end

    should "return 404 for actions that don't exist" do
      delete_auth "/post_flags/#{@post_flag.id}", @flagger
      assert_response 404
    end

    context "new action" do
      should "render" do
        get_auth new_post_flag_path, @flagger
        assert_response :success
        assert_select ".hint .desktop-only", text: "Ctrl+Enter to submit"
      end
    end

    context "show action" do
      should "show the flag" do
        get post_flag_path(@post_flag), as: :json

        assert_response :success
        assert_equal(@post_flag.id, response.parsed_body["id"])
        assert_equal("xxx", response.parsed_body["reason"])
      end
    end

    context "index action" do
      setup do
        @other_flag = create(:post_flag, post: create(:post, tag_string: "touhou"))
        @unrelated_flag = create(:post_flag, reason: "poor quality")
      end

      should "list the flags" do
        get post_flags_path

        assert_response :success
        assert_select "tbody tr", count: 3
        assert_select "#post-flag-#{@post_flag.id} td", text: /xxx/
      end

      should "render for json" do
        get post_flags_path, as: :json

        assert_response :success
        assert_equal([@unrelated_flag.id, @other_flag.id, @post_flag.id], response.parsed_body.pluck("id"))
      end

      should "hide flagger names from regular users" do
        get_auth post_flags_path, @user
        assert_response :success
        assert_select "tr#post-flag-#{@post_flag.id} .flagged-column a.user-gold", false
      end

      should "hide flagger names from uploaders" do
        get_auth post_flags_path, @uploader
        assert_response :success
        assert_select "tr#post-flag-#{@post_flag.id} .flagged-column a.user-gold", false
      end

      should "show flagger names to the flagger themselves" do
        get_auth post_flags_path, @flagger
        assert_response :success
        assert_select "tr#post-flag-#{@post_flag.id} .flagged-column a.user-gold", true
      end

      should "show flagger names to mods" do
        get_auth post_flags_path, @mod
        assert_response :success
        assert_select "tr#post-flag-#{@post_flag.id} .flagged-column a.user-gold", true
      end

      should "let mods see the flagger name on self-flagged posts" do
        @post_flag = create(:post_flag, creator: @mod, post: build(:post, uploader: @mod))
        get_auth post_flags_path, @mod

        assert_response :success
        assert_select "tr#post-flag-#{@post_flag.id} .flagged-column a.user-moderator", true
      end

      should "hide the flagger's ID in the API from regular users" do
        get_auth post_flags_path(search: { id: @post_flag.id }), @user, as: :json

        assert_response :success
        assert_equal(@post_flag.id, response.parsed_body.sole["id"])
        assert_equal(false, response.parsed_body.sole.key?("creator_id"))
      end

      should "hide the flagger's ID in the API from moderators who uploaded the post" do
        get_auth post_flags_path(search: { id: @post_flag.id }), @uploader, as: :json

        assert_response :success
        assert_equal(@post_flag.id, response.parsed_body.sole["id"])
        assert_equal(false, response.parsed_body.sole.key?("creator_id"))
      end

      should "show the flagger's ID in the API to the flagger themselves" do
        get_auth post_flags_path(search: { id: @post_flag.id }), @flagger, as: :json

        assert_response :success
        assert_equal(@flagger.id, response.parsed_body.sole["creator_id"])
      end

      should "show the flagger's ID in the API to other moderators" do
        get_auth post_flags_path(search: { id: @post_flag.id }), @mod, as: :json

        assert_response :success
        assert_equal(@flagger.id, response.parsed_body.sole["creator_id"])
      end

      context "as a normal user" do
        post_flags = respond_to_search.as_user { @user }

        should post_flags.search_params.with { [@unrelated_flag, @other_flag, @post_flag] }
        should post_flags.search_params(reason_matches: "poor quality").with { @unrelated_flag }
        should post_flags.search_params(category: "normal").with { [@unrelated_flag, @other_flag, @post_flag] }
        should post_flags.search_params(category: "deleted").with { [] }
        should post_flags.search_params(category: "bogus").with { [] }

        context "for posts that weren't approved in time" do
          setup do
            @unapproved_flag = create(:post_flag, creator: User.system, reason: PostFlag::Reasons::UNAPPROVED, is_deletion: true)
            @rejected_flag = create(:post_flag, creator: User.system, reason: "Unapproved in three days after returning to moderation queue (1 vote)", is_deletion: true)
          end

          should post_flags.search_params(category: "unapproved").with { @unapproved_flag }
          should post_flags.search_params(category: "rejected").with { @rejected_flag }
          should post_flags.search_params(category: "normal").with { [@unrelated_flag, @other_flag, @post_flag] }
        end

        context "using includes" do
          should post_flags.search_params(post_id: -> { @post.id }).with { @post_flag }
          should post_flags.search_params(post_tags_match: "touhou").with { @other_flag }
          should post_flags.search_params(post: { uploader_name: -> { @uploader.name }}).with { @post_flag }
          should post_flags.search_params(creator_id: -> { @flagger.id }).with { [] }
        end
      end

      context "when the user is the uploader" do
        should respond_to_search(creator_id: -> { @flagger.id }).as_user { @uploader }.with { [] }
      end

      context "when the user is a mod and not the uploader" do
        should respond_to_search(creator_id: -> { @flagger.id }).as_user { @mod }.with { @post_flag }
      end

      context "when the user is a mod and flags their own upload" do
        setup { @post_flag = create(:post_flag, creator: @mod, post: build(:post, uploader: @mod)) }

        should respond_to_search(creator_name: -> { @mod.name }).as_user { @mod }.with { @post_flag }
      end

      context "when the user is the flagger" do
        post_flags = respond_to_search.as_user { @flagger }

        should post_flags.search_params(creator_id: -> { @flagger.id }).with { @post_flag }
        should post_flags.search_params(creator_id: -> { @flagger.id }, status: "pending").with { @post_flag }
        should post_flags.search_params(creator_id: -> { @flagger.id }, status: PostFlag.statuses["pending"].to_s).with { @post_flag }
      end
    end

    context "create action" do
      should "return an error for a missing post" do
        post_auth post_flags_path, create(:user), params: { post_flag: { reason: "xxx" }}, as: :json
        assert_response 422
      end

      should "return an error for a post ID that isn't a whole number" do
        post = create(:post)
        post_auth post_flags_path, @flagger, params: { post_flag: { post_id: "#{post.id}abc", reason: "xxx" }}, as: :json

        assert_response 422
        assert_equal(["must exist"], response.parsed_body.dig("errors", "post"))
        assert_equal(false, post.reload.is_flagged?)
      end

      should "create a new flag over HTML" do
        @post = create(:post)
        post_auth post_flags_path, @flagger, params: { post_flag: { post_id: @post.id, reason: "xxx" }}

        assert_redirected_to PostFlag.last
        assert_equal(true, @post.reload.is_flagged?)
      end

      should "create a new flag" do
        @post = create(:post)
        post_auth post_flags_path, @flagger, params: { post_flag: { post_id: @post.id, reason: "xxx" }}, xhr: true

        assert_response :success
        assert_match(/location\.reload/, response.body)
        assert_equal(true, @post.reload.is_flagged?)
        assert_equal(1, @post.flags.count)
      end

      should "let an approver flag a post that was deleted and then reapproved" do
        post = create(:post, created_at: 4.weeks.ago)
        travel_to(1.week.ago) do
          post.delete!("bad quality", user: create(:approver))
          create(:post_approval, post: post)
        end

        post_auth post_flags_path, create(:approver), params: { post_flag: { post_id: post.id, reason: "duplicate" }}, as: :json

        assert_response 201
        assert_equal(true, post.reload.is_flagged?)
      end

      should "not allow flagging a flagged post" do
        @post = create(:flagged_post)
        post_auth post_flags_path, @flagger, params: { post_flag: { post_id: @post.id, reason: "xxx" }}, xhr: true

        assert_response :success
        assert_match(/Danbooru\.Utility\.error/, response.body)
        assert_equal(true, @post.reload.is_flagged?)
        assert_equal(0, @post.flags.count)
      end

      should "not allow flagging a deleted post" do
        @post = create(:deleted_post)
        post_auth post_flags_path, @flagger, params: { post_flag: { post_id: @post.id, reason: "xxx" }}, xhr: true

        assert_response :success
        assert_match(/Danbooru\.Utility\.error/, response.body)
        assert_equal(false, @post.reload.is_flagged?)
        assert_equal(true, @post.reload.is_deleted?)
        assert_equal(0, @post.flags.count)
      end

      should "not allow flagging a post that is not visible to the user" do
        @post = create(:post, is_banned: true)
        post_auth post_flags_path, @flagger, params: { post_flag: { post_id: @post.id, reason: "xxx" }}, xhr: true

        assert_response :success
        assert_match(/Danbooru\.Utility\.error/, response.body)
        assert_equal(false, @post.reload.is_flagged?)
        assert_equal(0, @post.flags.count)
      end

      should "not allow banned users to flag posts" do
        @post = create(:post)
        post_auth post_flags_path, create(:banned_user), params: { post_flag: { post_id: @post.id, reason: "xxx" }}, xhr: true

        assert_response 403
        assert_equal(false, @post.reload.is_flagged?)
        assert_equal(0, @post.flags.count)
      end
    end

    context "edit action" do
      should "allow the flagger to edit the flag" do
        get_auth edit_post_flag_path(@post_flag), @flagger

        assert_response :success
        assert_select "input[name='post_flag[reason]'][value='#{@post_flag.reason}']"
      end

      should "render as a dialog for the javascript format" do
        get_auth edit_post_flag_path(@post_flag), @flagger, xhr: true

        assert_response :success
        assert_includes response.body, "Danbooru.Dialog.open("
      end

      should "not allow the flagger to edit a resolved flag" do
        @post_flag.update!(status: "rejected")
        get_auth edit_post_flag_path(@post_flag), @flagger

        assert_response 403
      end

      should "not allow other users to edit the flag" do
        get_auth edit_post_flag_path(@post_flag), @mod

        assert_response 403
      end
    end

    context "update action" do
      should "allow the flagger to update the flag" do
        put_auth post_flag_path(@post_flag), @flagger, params: { post_flag: { reason: "no" }}

        assert_redirected_to @post_flag.post
        assert_equal("no", @post_flag.reload.reason)
      end

      should "allow the flagger to update the flag over ajax" do
        put_auth post_flag_path(@post_flag), @flagger, params: { post_flag: { reason: "no" }}, xhr: true

        assert_response :success
        assert_match(/location\.reload/, response.body)
        assert_equal("no", @post_flag.reload.reason)
      end

      should "return an error if the flag is too long" do
        put_auth post_flag_path(@post_flag), @flagger, params: { post_flag: { reason: "x" * 1000 }}

        assert_response :success
        assert_select "#notice", text: /Reason is too long/
        assert_equal("xxx", @post_flag.reload.reason)
      end

      should "return an error over ajax if the flag is too long" do
        put_auth post_flag_path(@post_flag), @flagger, params: { post_flag: { reason: "x" * 1000 }}, xhr: true

        assert_response :success
        assert_match(/Danbooru\.Utility\.error\(.*Reason is too long/, response.body)
        assert_equal("xxx", @post_flag.reload.reason)
      end

      should "not allow the flagger to update a resolved flag" do
        @post_flag.update!(status: "rejected")
        put_auth post_flag_path(@post_flag), @flagger, params: { post_flag: { reason: "no" }}

        assert_response 403
        assert_equal("xxx", @post_flag.reload.reason)
      end

      should "not allow other users to update the flag" do
        put_auth post_flag_path(@post_flag), @mod, params: { post_flag: { reason: "no" }}

        assert_response 403
        assert_equal("xxx", @post_flag.reload.reason)
      end
    end
  end
end
