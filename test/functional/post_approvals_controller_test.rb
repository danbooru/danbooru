require "test_helper"

class PostApprovalsControllerTest < ActionDispatch::IntegrationTest
  context "The post approvals controller" do
    setup do
      @approver = create(:approver)
    end

    context "create action" do
      should "return 404 for a nonexistent post" do
        post_auth post_approvals_path(post_id: 0, format: :json), create(:approver)
        assert_response 404
      end

      should "return 400 for a missing post" do
        post_auth post_approvals_path(format: :json), create(:approver)
        assert_response 400
      end

      context "for a pending post" do
        should "approve the post" do
          @post = create(:pending_post)
          post_auth post_approvals_path(post_id: @post.id, format: :js), @approver

          assert_response :success
          assert_equal(false, @post.reload.is_pending?)
        end
      end

      should "escape HTML in the error message" do
        @post = create(:pending_post)
        ActiveModel::Errors.any_instance.stubs(:any?).returns(true)
        ActiveModel::Errors.any_instance.stubs(:full_messages).returns(["<b>bad</b>"])
        post_auth post_approvals_path(post_id: @post.id, format: :js), @approver

        assert_response :success
        assert_no_match(/<b>|\\u003cb/, response.body)
      end

      context "for a deleted post" do
        should "undelete the post" do
          @post = create(:deleted_post)
          post_auth post_approvals_path(post_id: @post.id, format: :js), @approver

          assert_response :success
          assert_equal(false, @post.reload.is_deleted?)
        end

        should "move the post to the top of order:change searches" do
          deleted_post = travel_to(2.weeks.ago) { create(:deleted_post) }
          travel_to(1.week.ago) { create(:post) }

          post_auth post_approvals_path(post_id: deleted_post.id), @approver, as: :json
          assert_equal(true, deleted_post.reload.is_active?)

          get_auth posts_path(tags: "order:change"), @approver, as: :json
          assert_equal(deleted_post.id, response.parsed_body.pick("id"))
        end
      end

      context "for an appealed post" do
        should "undelete the post and mark the appeal as successful" do
          @appeal = create(:post_appeal)
          post_auth post_approvals_path(post_id: @appeal.post_id, format: :js), @approver

          assert_response :success
          assert_equal(false, @appeal.reload.post.is_deleted?)
          assert_equal(true, @appeal.succeeded?)
        end
      end

      context "for a flagged post" do
        should "approve the post and mark the flag as rejected" do
          @flag = create(:post_flag)
          post_auth post_approvals_path(post_id: @flag.post_id, format: :js), @approver

          assert_response :success
          assert_equal(false, @flag.reload.post.is_deleted?)
          assert_equal(false, @flag.post.is_flagged?)
          assert_equal(true, @flag.rejected?)
        end
      end

      should "not allow non-approvers to approve posts" do
        @post = create(:pending_post)
        post_auth post_approvals_path(post_id: @post.id, format: :js), create(:user)

        assert_response 403
        assert_equal(true, @post.reload.is_pending?)
      end

      should "not allow banned approvers to approve posts" do
        @post = create(:pending_post)
        post_auth post_approvals_path(post_id: @post.id, format: :js), create(:banned_user, level: User::Levels::APPROVER)

        assert_response 403
        assert_equal(true, @post.reload.is_pending?)
      end

      should "let an approver approve a post they rejected earlier" do
        disapproval = create(:post_disapproval, reason: "poor_quality")

        post_auth post_approvals_path(post_id: disapproval.post_id), disapproval.user, as: :json

        assert_response 201
        assert_equal(true, disapproval.post.reload.is_active?)
        assert_equal(disapproval.user, disapproval.post.approver)
      end
    end

    context "index action" do
      setup do
        @post = create(:pending_post, tag_string: "touhou", uploader: build(:user, created_at: 2.weeks.ago))
        @post_approval = create(:post_approval, post: @post)
        @user_approval = create(:post_approval, user: @approver)
        @unrelated_approval = create(:post_approval)
      end

      should "show the approved posts and who approved them" do
        get post_approvals_path

        assert_response :success
        assert_select "#post_#{@post.id}"
        assert_select "a", text: @approver.pretty_name
      end

      should respond_to_search.with { [@unrelated_approval, @user_approval, @post_approval] }
      should respond_to_search(user_name: -> { @approver.name }).with { @user_approval }
      should respond_to_search(post_tags_match: "touhou").with { @post_approval }
      should respond_to_search(post: { uploader_name: -> { @post.uploader.name }}).with { @post_approval }
    end

    context "show action" do
      setup do
        @approval = create(:post_approval)
      end

      should "render for html" do
        get post_approval_path(@approval)

        assert_redirected_to post_approvals_path(search: { id: @approval.id })
      end

      should "return the approval as JSON" do
        get post_approval_path(@approval), as: :json

        assert_response :success
        assert_equal(@approval.id, response.parsed_body["id"])
      end
    end
  end
end
