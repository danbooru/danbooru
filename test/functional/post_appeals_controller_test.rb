require "test_helper"

class PostAppealsControllerTest < ActionDispatch::IntegrationTest
  context "The post appeals controller" do
    setup do
      @user = create(:user)
      @post = create(:deleted_post)
    end

    should "return 404 for actions that don't exist" do
      @post_appeal = create(:post_appeal, post: @post, creator: @user)

      delete_auth "/post_appeals/#{@post_appeal.id}", @user
      assert_response 404
    end

    context "new action" do
      should "render" do
        get_auth new_post_appeal_path, @user

        assert_response :success
        assert_select "input[name='post_appeal[reason]']"
      end

      should "say how many appeals are left when the user has a pending appeal" do
        user = create(:user)
        create(:post_appeal, creator: user)

        get_auth new_post_appeal_path(post_appeal: { post_id: create(:deleted_post).id }), user
        assert_response :success
        assert_select "p", text: /Remaining appeals: 0/
      end
    end

    context "show action" do
      should "render" do
        @appeal = create(:post_appeal)
        get post_appeal_path(@appeal)
        assert_redirected_to post_appeals_path(search: { id: @appeal.id })
      end
    end

    context "index action" do
      setup do
        as(@user) do
          @post_appeal = create(:post_appeal, post: @post, creator: @user)
          @unrelated_appeal = create(:post_appeal, reason: "Good.")
          @resolved_appeal = create(:post_appeal)
          @resolved_appeal.post.update(is_deleted: false)
        end
      end

      should "list the appeals" do
        get_auth post_appeals_path, @user

        assert_response :success
        assert_select "tbody tr", count: 3
        assert_select "#post-appeal-#{@unrelated_appeal.id} td", text: /Good\./
      end

      should respond_to_search.with { [@resolved_appeal, @unrelated_appeal, @post_appeal] }
      should respond_to_search(reason_matches: "Good.").with { @unrelated_appeal }

      should respond_to_search(post_id: -> { @post.id }).with { @post_appeal }
      should respond_to_search(post: { is_deleted: "true" }).with { [@unrelated_appeal, @post_appeal] }
      should respond_to_search(creator_name: -> { @user.name }).with { @post_appeal }
    end

    context "create action" do
      should "return an error for a missing post" do
        post_auth post_appeals_path, create(:user), params: { post_appeal: { reason: "xxx" }}, as: :json
        assert_response 422
      end

      should "return an error for a post ID that isn't a whole number" do
        assert_no_difference("PostAppeal.count") do
          post_auth post_appeals_path, @user, params: { post_appeal: { post_id: "#{@post.id}abc", reason: "xxx" }}, as: :json
        end

        assert_response 422
        assert_equal(["must exist"], response.parsed_body.dig("errors", "post"))
      end

      context "appealing a deleted post" do
        should "create a new appeal" do
          @post = create(:deleted_post)

          assert_difference("PostAppeal.count", 1) do
            post_auth post_appeals_path, @user, params: { post_appeal: { post_id: @post.id, reason: "xxx" }}, as: :json
          end

          assert_response :success
        end
      end

      context "appealing a flagged post" do
        should "fail" do
          @flag = create(:post_flag)

          assert_no_difference("PostAppeal.count") do
            post_auth post_appeals_path, @user, params: { post_appeal: { post_id: @flag.post.id, reason: "xxx" }}, as: :json
          end

          assert_response 422
          assert_equal(["cannot be appealed"], response.parsed_body.dig("errors", "post"))
        end
      end

      context "appealing a pending post" do
        should "fail" do
          @post = create(:pending_post)

          assert_no_difference("PostAppeal.count") do
            post_auth post_appeals_path, @user, params: { post_appeal: { post_id: @post.id, reason: "xxx" }}, as: :json
          end

          assert_response 422
          assert_equal(["cannot be appealed"], response.parsed_body.dig("errors", "post"))
        end
      end

      context "appealing an already appealed post" do
        should "fail" do
          @appeal = create(:post_appeal)

          assert_no_difference("PostAppeal.count") do
            post_auth post_appeals_path, @user, params: { post_appeal: { post_id: @appeal.post.id, reason: "xxx" }}, as: :json
          end

          assert_response 422
          assert_equal(["cannot be appealed"], response.parsed_body.dig("errors", "post"))
        end
      end

      context "appealing a banned post" do
        should "fail for a member" do
          @post = create(:deleted_post, is_banned: true)

          assert_no_difference("PostAppeal.count") do
            post_auth post_appeals_path, @user, params: { post_appeal: { post_id: @post.id, reason: "xxx" }}, as: :json
          end

          assert_response 422
          assert_equal(["cannot be appealed"], response.parsed_body.dig("errors", "post"))
        end

        should "succeed for an approver" do
          @post = create(:deleted_post, is_banned: true)

          assert_difference("PostAppeal.count", 1) do
            post_auth post_appeals_path, create(:approver), params: { post_appeal: { post_id: @post.id, reason: "xxx" }}, as: :json
          end

          assert_response :success
        end
      end

      context "appealing a level-restricted post" do
        should "fail for a member" do
          stub_const(Post, :RESTRICTED_TAGS_REGEX, /(?:^| )restricted_tag(?:$| )/) do
            @post = create(:deleted_post, tag_string: "restricted_tag")

            assert_no_difference("PostAppeal.count") do
              post_auth post_appeals_path, @user, params: { post_appeal: { post_id: @post.id, reason: "xxx" }}, as: :json
            end

            assert_response 422
            assert_equal(["cannot be appealed"], response.parsed_body.dig("errors", "post"))
          end
        end

        should "succeed for a gold user" do
          stub_const(Post, :RESTRICTED_TAGS_REGEX, /(?:^| )restricted_tag(?:$| )/) do
            @post = create(:deleted_post, tag_string: "restricted_tag")

            assert_difference("PostAppeal.count", 1) do
              post_auth post_appeals_path, create(:gold_user), params: { post_appeal: { post_id: @post.id, reason: "xxx" }}, as: :json
            end

            assert_response :success
          end
        end
      end

      should "not allow banned users to appeal posts" do
        assert_no_difference("PostAppeal.count") do
          post_auth post_appeals_path, create(:banned_user), params: { post_appeal: { post_id: @post.id, reason: "xxx" }}, as: :json
        end

        assert_response 403
      end

      should "show an appealed post again to an approver who rejected it before it was deleted" do
        disapproval = create(:post_disapproval, post: create(:deleted_post))

        get_auth modqueue_index_path, disapproval.user, as: :json
        assert_equal([], response.parsed_body.pluck("id"))

        post_auth post_appeals_path, create(:user), params: { post_appeal: { post_id: disapproval.post_id, reason: "good art" }}, as: :json
        assert_response 201

        get_auth modqueue_index_path, disapproval.user, as: :json
        assert_equal([disapproval.post_id], response.parsed_body.pluck("id"))
      end
    end

    context "edit action" do
      should "allow the appealer to edit the appeal" do
        @appealer = create(:user)
        @post_appeal = create(:post_appeal, creator: @appealer, reason: "xxx")
        get_auth edit_post_appeal_path(@post_appeal), @appealer

        assert_response :success
        assert_select "input[name='post_appeal[reason]'][value='xxx']"
      end

      should "render as a dialog for the javascript format" do
        @appealer = create(:user)
        @post_appeal = create(:post_appeal, creator: @appealer, reason: "xxx")
        get_auth edit_post_appeal_path(@post_appeal), @appealer, xhr: true

        assert_response :success
        assert_includes response.body, "Danbooru.Dialog.open("
      end
    end

    context "update action" do
      should "allow the appealer to update the appeal" do
        @appealer = create(:user)
        @post_appeal = create(:post_appeal, creator: @appealer, reason: "xxx")
        put_auth post_appeal_path(@post_appeal), @appealer, params: { post_appeal: { reason: "yes" }}

        assert_redirected_to @post_appeal.post
        assert_equal("yes", @post_appeal.reload.reason)
      end

      should "allow the appealer to update the appeal over ajax" do
        @appealer = create(:user)
        @post_appeal = create(:post_appeal, creator: @appealer, reason: "xxx")
        put_auth post_appeal_path(@post_appeal), @appealer, params: { post_appeal: { reason: "yes" }}, xhr: true

        assert_response :success
        assert_match(/location\.reload/, response.body)
        assert_equal("yes", @post_appeal.reload.reason)
      end

      should "return an error if the appeal is too long" do
        @appealer = create(:user)
        @post_appeal = create(:post_appeal, creator: @appealer, reason: "xxx")
        put_auth post_appeal_path(@post_appeal), @appealer, params: { post_appeal: { reason: "x" * 1000 }}

        assert_response :success
        assert_select "#notice", text: /Reason is too long/
        assert_equal("xxx", @post_appeal.reload.reason)
      end

      should "return an error over ajax if the appeal is too long" do
        @appealer = create(:user)
        @post_appeal = create(:post_appeal, creator: @appealer, reason: "xxx")
        put_auth post_appeal_path(@post_appeal), @appealer, params: { post_appeal: { reason: "x" * 1000 }}, xhr: true

        assert_response :success
        assert_match(/Danbooru\.Utility\.error\(.*Reason is too long/, response.body)
        assert_equal("xxx", @post_appeal.reload.reason)
      end

      should "not allow the appealer to update a rejected appeal" do
        @appealer = create(:user)
        @post_appeal = create(:post_appeal, creator: @appealer, reason: "xxx", status: "rejected")
        put_auth post_appeal_path(@post_appeal), @appealer, params: { post_appeal: { reason: "no" }}

        assert_response 403
        assert_equal("xxx", @post_appeal.reload.reason)
      end

      should "not allow the appealer to update the appeal while banned" do
        @appealer = create(:banned_user)
        @post_appeal = create(:post_appeal, creator: @appealer, reason: "xxx")
        put_auth post_appeal_path(@post_appeal), @appealer, params: { post_appeal: { reason: "no" }}

        assert_response 403
        assert_equal("xxx", @post_appeal.reload.reason)
      end

      should "not allow other users to update the appeal" do
        @post_appeal = create(:post_appeal, reason: "xxx")
        put_auth post_appeal_path(@post_appeal), create(:mod_user), params: { post_appeal: { reason: "no" }}

        assert_response 403
        assert_equal("xxx", @post_appeal.reload.reason)
      end
    end
  end
end
