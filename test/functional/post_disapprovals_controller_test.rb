require "test_helper"

class PostDisapprovalsControllerTest < ActionDispatch::IntegrationTest
  context "The post disapprovals controller" do
    setup do
      @approver = create(:approver)
      @post = create(:pending_post, tag_string: "touhou", uploader: build(:user, created_at: 2.weeks.ago))
    end

    should "return 404 for actions that don't exist" do
      @post_disapproval = create(:post_disapproval, post: @post, user: @approver)

      delete_auth "/post_disapprovals/#{@post_disapproval.id}", @approver
      assert_response 404
    end

    context "new action" do
      should "render for html and js" do
        get_auth new_post_disapproval_path(post_disapproval: { post_id: @post.id }), @approver
        assert_response :success

        get_auth new_post_disapproval_path(post_disapproval: { post_id: @post.id }), @approver, xhr: true, as: :js
        assert_response :success
        assert_includes response.body, "Danbooru.Dialog.open("
      end

      should "not allow non-approvers" do
        get_auth new_post_disapproval_path(post_disapproval: { post_id: @post.id }), create(:user)
        assert_response 403
      end

      should "return 404 for a nonexistent post" do
        get_auth new_post_disapproval_path(post_disapproval: { post_id: 0 }), @approver
        assert_response 404
      end
    end

    context "edit action" do
      setup do
        @post_disapproval = create(:post_disapproval, post: @post, user: @approver, reason: "poor_quality")
      end

      should "render for html and js" do
        get_auth edit_post_disapproval_path(@post_disapproval), @approver
        assert_response :success

        get_auth edit_post_disapproval_path(@post_disapproval), @approver, xhr: true, as: :js
        assert_response :success
        assert_includes response.body, "Danbooru.Dialog.open("
      end

      should "not allow editing by another user" do
        get_auth edit_post_disapproval_path(@post_disapproval), create(:approver)
        assert_response 403
      end
    end

    context "create action" do
      should "create a disapproval" do
        assert_difference("PostDisapproval.count", 1) do
          post_auth post_disapprovals_path, @approver, params: { post_disapproval: { post_id: @post.id, reason: "breaks_rules" }, format: "js" }
          assert_response :success
        end
      end

      should "escape HTML in the error message" do
        ActiveModel::Errors.any_instance.stubs(:any?).returns(true)
        ActiveModel::Errors.any_instance.stubs(:full_messages).returns(["<b>bad</b>"])
        post_auth post_disapprovals_path, @approver, params: { post_disapproval: { post_id: @post.id, reason: "breaks_rules" }, format: "js" }

        assert_response :success
        assert_no_match(/<b>|\\u003cb/, response.body)
      end

      should "render for json" do
        assert_difference("PostDisapproval.count", 1) do
          post_auth post_disapprovals_path, @approver, params: { post_disapproval: { post_id: @post.id, reason: "breaks_rules" }, format: "json" }
          assert_response :success
        end
      end

      should "not allow non-approvers to create disapprovals" do
        assert_difference("PostDisapproval.count", 0) do
          post_auth post_disapprovals_path, create(:user), params: { post_disapproval: { post_id: @post.id, reason: "breaks_rules" }, format: "json" }
          assert_response 403
        end
      end

      should "not allow disapproving active posts" do
        assert_difference("PostDisapproval.count", 0) do
          @post.update!(is_pending: false)
          post_auth post_disapprovals_path, @approver, params: { post_disapproval: { post_id: @post.id, reason: "breaks_rules" }, format: "js" }
          assert_response :success
        end
      end

      should "update existing disapprovals" do
        @disapproval = create(:post_disapproval, post: @post, user: @approver, reason: "disinterest")
        post_auth post_disapprovals_path, @approver, params: { post_disapproval: { post_id: @post.id, reason: "breaks_rules" }, format: "js" }
        assert_response :success
        assert_equal("breaks_rules", @disapproval.reload.reason)
      end

      should "not update an existing disapproval when given a post ID that isn't a whole number" do
        disapproval = create(:post_disapproval, post: @post, user: @approver, reason: "disinterest")
        post_auth post_disapprovals_path, @approver, params: { post_disapproval: { post_id: "#{@post.id}abc", reason: "breaks_rules" }}, as: :json

        assert_response 422
        assert_equal("disinterest", disapproval.reload.reason)
      end

      should "keep the message of an existing disapproval when only the reason is given" do
        disapproval = create(:post_disapproval, post: @post, user: @approver, reason: "poor_quality", message: "bad anatomy")
        post_auth post_disapprovals_path, @approver, params: { post_disapproval: { post_id: @post.id, reason: "breaks_rules" }}, xhr: true

        assert_response :success
        assert_equal("breaks_rules", disapproval.reload.reason)
        assert_equal("bad anatomy", disapproval.message)
      end

      should "allow disapproving appealed posts" do
        post = create(:post_appeal, post: create(:deleted_post)).post
        post_auth post_disapprovals_path, @approver, params: { post_disapproval: { post_id: post.id, reason: "poor_quality" }}, as: :json

        assert_response 201
        assert_equal(["poor_quality"], post.disapprovals.pluck(:reason))
      end

      should "re-render the form on an html request with a missing post" do
        assert_no_difference("PostDisapproval.count") do
          post_auth post_disapprovals_path, @approver, params: { post_disapproval: { post_id: 0, reason: "breaks_rules" }}
          assert_response :success
        end
      end

      should "show an error on a js request with a missing post" do
        post_auth post_disapprovals_path(format: :js), @approver, params: { post_disapproval: { post_id: 0, reason: "breaks_rules" }}, xhr: true

        assert_response :success
        assert_js_notice(:error, "Error: Post must exist")
      end

      should "not show an empty post number on a js request when the post ID isn't a whole number" do
        post_auth post_disapprovals_path(format: :js), @approver, params: { post_disapproval: { post_id: "#{@post.id}abc", reason: "breaks_rules" }}, xhr: true

        assert_response :success
        assert_js_notice(:error, "Error: Post must exist")
      end
    end

    context "index action" do
      setup do
        @post_disapproval = create(:post_disapproval, post: @post)
        @user_disapproval = create(:post_disapproval, user: @approver)
        @unrelated_disapproval = create(:post_disapproval, message: "bad")
      end

      should "return 422 for true/false params that aren't true or false" do
        get_auth post_disapprovals_path, create(:mod_user), params: { search: { has_message: "abc" }}, as: :json
        assert_response 422
        assert_equal("has_message must be true or false", response.parsed_body["message"])
      end

      should "list the disapprovals" do
        get post_disapprovals_path

        assert_response :success
        assert_select "tbody tr", count: 3
        assert_select "#post-disapproval-#{@unrelated_disapproval.id} td", text: /bad/
      end

      should "render the post link as dtext so it has a tooltip" do
        get post_disapprovals_path
        assert_response :success
        assert_select "tr#post-disapproval-#{@post_disapproval.id} a.dtext-post-id-link[href=?]", post_path(@post), true
      end

      should respond_to_search.with { [@unrelated_disapproval, @user_disapproval, @post_disapproval] }
      should respond_to_search(message: "bad").with { @unrelated_disapproval }

      should "order disapprovals by post" do
        @post_disapproval.update!(post: create(:pending_post))

        get post_disapprovals_path(search: { order: "post_id" }), as: :json
        assert_equal([@post_disapproval.id, @unrelated_disapproval.id, @user_disapproval.id], response.parsed_body.pluck("id"))
      end

      context "using includes" do
        should respond_to_search(post_tags_match: "touhou").with { @post_disapproval }
        should respond_to_search(post: { uploader_name: -> { @post.uploader.name }}).with { @post_disapproval }
      end

      should "allow mods to see disapprover names" do
        get_auth post_disapprovals_path, create(:mod_user)
        assert_response :success
        assert_select "tr#post-disapproval-#{@post_disapproval.id} .created-column a.user-approver", true
      end

      should "not allow non-mods to see disapprover names" do
        get post_disapprovals_path
        assert_response :success
        assert_select "tr#post-disapproval-#{@post_disapproval.id} .created-column a.user-approver", false
      end

      should "hide the disapprover's ID in the API from regular users" do
        get_auth post_disapprovals_path(search: { id: @user_disapproval.id }), create(:user), as: :json

        assert_response :success
        assert_equal(@user_disapproval.id, response.parsed_body.sole["id"])
        assert_equal(false, response.parsed_body.sole.key?("user_id"))
      end

      should "show the disapprover's ID in the API to the disapprover themselves" do
        get_auth post_disapprovals_path(search: { id: @user_disapproval.id }), @approver, as: :json

        assert_response :success
        assert_equal(@approver.id, response.parsed_body.sole["user_id"])
      end

      should "show the disapprover's ID in the API to moderators" do
        get_auth post_disapprovals_path(search: { id: @user_disapproval.id }), create(:mod_user), as: :json

        assert_response :success
        assert_equal(@approver.id, response.parsed_body.sole["user_id"])
      end

      context "when a non-mod searches by disapprover name" do
        should respond_to_search(user_name: -> { @approver.name }).with { [] }
        should respond_to_search(user_name: -> { @approver.name }).as_user { create(:approver) }.with { [] }
      end

      context "when a mod searches by disapprover name" do
        should respond_to_search(user_name: -> { @approver.name }).as_user { create(:mod_user) }.with { @user_disapproval }
      end

      context "when a disapprover searches by their own name" do
        should respond_to_search(user_name: -> { @approver.name }).as_user { @approver }.with { @user_disapproval }
      end

      should "search by has_message" do
        blank_disapproval = create(:post_disapproval, message: "")

        get post_disapprovals_path(search: { has_message: "no" }), as: :json
        assert_response :success
        assert_equal([blank_disapproval.id], response.parsed_body.pluck("id"))

        get post_disapprovals_path(search: { has_message: "yes" }), as: :json
        assert_response :success
        assert_equal([@unrelated_disapproval.id, @user_disapproval.id, @post_disapproval.id], response.parsed_body.pluck("id"))
      end
    end

    context "show action" do
      setup do
        @disapproval = create(:post_disapproval)
      end

      should "render for html" do
        get post_disapproval_path(@disapproval)

        assert_redirected_to post_disapprovals_path(search: { id: @disapproval.id })
      end

      should "render for json" do
        get post_disapproval_path(@disapproval), as: :json

        assert_response :success
        assert_equal(@disapproval.id, response.parsed_body["id"])
        assert_equal(@disapproval.reason, response.parsed_body["reason"])
      end
    end

    context "update action" do
      setup do
        @post = create(:pending_post)
        @approver = create(:approver)
        @another_approver = create(:approver)
        @post_disapproval = create(:post_disapproval, post: @post, user: @approver, reason: "poor_quality")
      end

      should "allow editing of disapprovals" do
        put_auth post_disapproval_path(@post_disapproval), @approver, params: { post_disapproval: { reason: "breaks_rules" }}

        assert_redirected_to(@post)
        assert_equal("breaks_rules", @post_disapproval.reload.reason)
      end

      should "not allow editing by another user" do
        put_auth post_disapproval_path(@post_disapproval), @another_approver, params: { post_disapproval: { reason: "disinterest" }}

        assert_response 403
        assert_equal("poor_quality", @post_disapproval.reload.reason)
      end

      should "not allow editing after the post has left the modqueue" do
        @post.delete!("bad", user: User.system)
        put_auth post_disapproval_path(@post_disapproval), @approver, params: { post_disapproval: { reason: "breaks_rules" }}

        assert_response 403
        assert_equal("poor_quality", @post_disapproval.reload.reason)
      end
    end
  end
end
