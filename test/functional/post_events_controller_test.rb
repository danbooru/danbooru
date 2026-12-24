require "test_helper"

class PostEventsControllerTest < ActionDispatch::IntegrationTest
  context "The post events controller" do
    context "index action" do
      setup do
        @user = create(:user)
        @post = create(:pending_post, uploader: @user, created_at: 1.hour.ago)

        @approval = create(:post_approval, post: @post)
        @flag = create(:post_flag, post: @post, creator: @user, is_deletion: true)
        @post.update!(is_deleted: true)
        @appeal = create(:post_appeal, post: @post, creator: @user)
        @disapproval = create(:post_disapproval, post: @post, user: @user)
        @replacement = create(:post_replacement, post: @post, creator: @user)

        create(:mod_action, category: :post_delete, description: "deleted post ##{@post.id}", subject: @post)
        create(:mod_action, category: :post_undelete, description: "undeleted post ##{@post.id}", subject: @post)
        create(:mod_action, category: :post_ban, description: "banned post ##{@post.id}", subject: @post)
        create(:mod_action, category: :post_unban, description: "unbanned post ##{@post.id}", subject: @post)
        create(:mod_action, category: :post_move_favorites, description: "moved favorites from post ##{@post.id} to post #1234", subject: @post)
        create(:mod_action, category: :post_regenerate, description: "regenerated post ##{@post.id}", subject: @post)
        create(:mod_action, category: :post_regenerate_iqdb, description: "regenerated IQDB for post ##{@post.id}", subject: @post)
        create(:mod_action, category: :post_note_lock_create, description: "locked notes for post ##{@post.id}", subject: @post)
        create(:mod_action, category: :post_note_lock_delete, description: "unlocked notes for post ##{@post.id}", subject: @post)
        create(:mod_action, category: :post_rating_lock_create, description: "locked rating for post ##{@post.id}", subject: @post)
        create(:mod_action, category: :post_rating_lock_delete, description: "unlocked ratineg for post ##{@post.id}", subject: @post)
      end

      should "return 422 for a category param that isn't a string" do
        get post_events_path, params: { search: { category: ["Approval"] }}, as: :json
        assert_response 422
        assert_equal("category must be a string", response.parsed_body["message"])
      end

      should "render for a global listing" do
        get post_events_path

        assert_response :success
      end

      should "not show the old md5 of a replacement on a post the user can't see" do
        @hidden_replacement = create(:post_replacement)
        @hidden_replacement.post.update!(is_banned: true)
        @hidden_replacement.update!(old_file_size: nil, old_media_asset: nil)
        get post_post_events_path(@hidden_replacement.post_id)

        assert_response :success
        assert_no_match(@hidden_replacement.old_md5, response.body)
      end

      should "render for a single post listing" do
        get post_post_events_path(@post.id)

        assert_response :success
      end

      should "show reasons that are only a period" do
        @flag.update!(reason: ".")
        @appeal.update!(reason: ".")
        @disapproval.update!(reason: "poor_quality", message: ".")
        get post_post_events_path(@post.id)

        assert_response :success
        text = response.parsed_body.text.squish
        assert_includes(text, "was flagged (.).")
        assert_includes(text, "was appealed by #{@user.name} (.).")
        assert_includes(text, "was disapproved (poor quality: .).")
      end

      should "render for a json response" do
        get post_events_path, as: :json

        assert_response :success
      end

      should "allow searching by category" do
        get post_events_path(search: { category: "Upload" }), as: :json
        assert_equal([["Post", @post.id]], response.parsed_body.pluck("model_type", "model_id"))

        get post_events_path(search: { category: "Flag" }), as: :json
        assert_equal([["PostFlag", @flag.id]], response.parsed_body.pluck("model_type", "model_id"))

        get post_events_path(search: { category: "Delete" }), as: :json
        assert_equal([["ModAction", ModAction.post_delete.first.id]], response.parsed_body.pluck("model_type", "model_id"))
      end

      should respond_to_search(category: "Blah").with { [] }

      should "order events by date" do
        get post_events_path(search: { order: "event_at_asc" }), as: :json
        dates = response.parsed_body.pluck("event_at")

        assert_equal(["Post", @post.id], response.parsed_body.first.values_at("model_type", "model_id"))
        assert_equal(dates.sort, dates)
      end

      context "for a moderator" do
        should "render" do
          get_auth post_events_path, create(:mod_user)
          assert_response :success
        end

        should "allow searching flags by creator" do
          get_auth post_events_path(search: { creator_name: @user.name }), create(:mod_user), as: :json

          assert_response :success
          assert_equal(5, response.parsed_body.size)
          assert_equal(@flag.creator_id, response.parsed_body.find { |event| event["model_type"] == "PostFlag" }["creator_id"])
          assert_equal(@disapproval.user_id, response.parsed_body.find { |event| event["model_type"] == "PostDisapproval" }["creator_id"])
        end

        should "include the creator_id in the API" do
          get_auth post_events_path, create(:mod_user), as: :json

          assert_response :success
          assert_equal(@flag.creator_id, response.parsed_body.find { |event| event["model_type"] == "PostFlag" }["creator_id"])
        end
      end

      context "for a non-moderator" do
        should "not allow searching flags by creator" do
          get post_events_path(search: { creator_name: @user.name }), as: :json

          assert_response :success
          assert_equal(3, response.parsed_body.size)
          assert_nil(response.parsed_body.find { |event| event["model_type"] == "PostFlag" })
          assert_nil(response.parsed_body.find { |event| event["model_type"] == "PostDisapproval" })
        end

        should "not include the creator_id in the API" do
          get post_events_path, as: :json

          assert_response :success
          assert_nil(response.parsed_body.find { |event| event["model_type"] == "PostFlag" }["creator_id"])
        end
      end

      should "return 400 for a post_id param that is an array or hash" do
        get post_events_path(post_id: [@post.id])
        assert_response 400

        get post_events_path(post_id: { a: @post.id })
        assert_response 400
      end

      should "return 422 for a search[post_id] param that is an array or hash" do
        get post_events_path(search: { post_id: [@post.id] })
        assert_response 422

        get post_events_path(search: { post_id: { a: @post.id }})
        assert_response 422
      end
    end
  end
end
