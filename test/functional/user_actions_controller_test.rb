require "test_helper"

class UserActionsControllerTest < ActionDispatch::IntegrationTest
  context "The user actions controller" do
    should "not have a show page" do
      get "/user_actions/1"
      assert_response 404

      get "/user_actions/1.json"
      assert_response 404
    end

    context "index action" do
      setup do
        @user = create(:user)

        as(@user) do
          create(:artist)
          create(:artist_commentary)
          create(:ban)
          create(:bulk_update_request)
          create(:comment)
          create(:comment_vote)
          create(:dmail)
          create(:favorite_group)
          create(:forum_post)
          create(:forum_post_vote)
          create(:forum_topic)
          create(:mod_action)
          create(:moderation_report)
          create(:note)
          create(:post)
          create(:post_appeal)
          create(:post_approval)
          create(:post_disapproval)
          create(:post_flag)
          create(:post_replacement)
          create(:post_vote)
          create(:wiki_page)
          create(:saved_search)
          create(:tag)
          create(:tag_alias)
          create(:tag_implication)
          create(:upload)
          create(:user_event)
          create(:user_feedback)
          create(:user_name_change_request)
          create(:user_upgrade)
          create(:wiki_page)
        end
      end

      should "render for a superadmin" do
        get_auth user_actions_path(limit: 1000), create(:superadmin_user)
        assert_response :success
      end

      should "render for an admin" do
        get_auth user_actions_path(limit: 1000), create(:admin_user)
        assert_response :success
      end

      should "render for a mod" do
        get_auth user_actions_path(limit: 1000), create(:moderator_user)
        assert_response :success
      end

      should "only show dmails to moderators if they were reported or sent by the moderator" do
        moderator = create(:moderator_user)
        own_dmail = create(:dmail, owner: moderator, from: moderator, to: @user)
        private_dmail = create(:dmail, owner: @user, from: @user, to: create(:user))
        reported_dmail = create(:dmail, owner: @user, from: @user, to: create(:user))
        create(:moderation_report, model: reported_dmail)

        get_auth user_actions_path(limit: 1000), moderator, as: :json

        assert_response :success
        dmail_ids = response.parsed_body.select { it["model_type"] == "Dmail" }.pluck("model_id")
        assert_includes(dmail_ids, own_dmail.id)
        assert_includes(dmail_ids, reported_dmail.id)
        assert_not_includes(dmail_ids, private_dmail.id)
      end

      should "fail for a normal user" do
        get_auth user_actions_path(limit: 1000), create(:user)
        assert_response 403
      end

      should "render when filtering on a single user" do
        get_auth user_actions_path(user_id: @user.id, limit: 1000), create(:moderator_user)
        assert_response :success
      end

      should "render for /user/:id/actions" do
        get_auth user_user_actions_path(@user, limit: 1000), create(:moderator_user)
        assert_response :success
      end

      should "link saved searches to their search" do
        saved_search = create(:saved_search, query: "touhou solo", user: create(:moderator_user))
        get_auth user_user_actions_path(saved_search.user), saved_search.user

        assert_response :success
        assert_select "a[href='#{posts_path(tags: "touhou solo")}']", text: "touhou solo"
      end

      should "return the full date and time of each event" do
        comment = travel_to(Time.zone.parse("2025-06-15 12:34:56")) { create(:comment) }

        get_auth user_user_actions_path(comment.creator, format: :json), create(:moderator_user)

        assert_response :success
        assert_equal(comment.created_at, Time.zone.parse(response.parsed_body.first["event_at"]))
      end

      context "for flags on the moderator's own uploads" do
        setup do
          @mod = create(:moderator_user)
          @flagger = create(:user)
          @own_flag = create(:post_flag, post: create(:post, uploader: @mod), creator: @flagger)
          @other_flag = create(:post_flag, creator: @flagger)
          @mod_flag = create(:post_flag, post: create(:post, uploader: @mod), creator: @mod, is_deletion: true)
        end

        should "not show flags by other users" do
          get_auth user_actions_path(format: :json, search: { model_type: "PostFlag" }), @mod

          assert_response :success
          assert_not_includes(response.parsed_body.pluck("model_id"), @own_flag.id)
          assert_includes(response.parsed_body.pluck("model_id"), @other_flag.id)
          assert_includes(response.parsed_body.pluck("model_id"), @mod_flag.id)
        end

        should "not show flags by other users when filtering by the flagger" do
          get_auth user_actions_path(format: :json, search: { user_id: @flagger.id, model_type: "PostFlag" }), @mod

          assert_response :success
          assert_equal([@other_flag.id], response.parsed_body.pluck("model_id"))
        end
      end

      context "for a BUR in a private forum topic" do
        setup do
          @mod = create(:moderator_user)
          @admin = create(:admin_user)
          @admin_topic = create(:forum_topic, title: "Secret admin topic", min_level: User::Levels::ADMIN)
          @bur = as(@admin) { create(:bulk_update_request, user: @admin, forum_topic: @admin_topic) }
        end

        should "not show the topic title to a moderator" do
          get_auth user_actions_path(search: { model_type: "BulkUpdateRequest", user_id: @admin.id }), @mod

          assert_response :success
          assert_not_includes(response.body, "Secret admin topic")
        end

        should "show the topic title to an admin" do
          get_auth user_actions_path(search: { model_type: "BulkUpdateRequest", user_id: @admin.id }), @admin

          assert_response :success
          assert_includes(response.body, "Secret admin topic")
        end

        should "render when the BUR has no forum topic" do
          @bur.update!(forum_topic: nil, forum_post: nil)
          get_auth user_actions_path(search: { model_type: "BulkUpdateRequest", user_id: @admin.id }), @admin

          assert_response :success
        end
      end

      should "return 400 for a user_id param that is an array or hash" do
        get_auth user_actions_path(user_id: [@user.id]), create(:moderator_user)
        assert_response 400

        get_auth user_actions_path(user_id: { a: @user.id }), create(:moderator_user)
        assert_response 400
      end

      should "return 422 for a search[user_id] param that is an array or hash" do
        get_auth user_actions_path(search: { user_id: [@user.id] }), create(:moderator_user)
        assert_response 422

        get_auth user_actions_path(search: { user_id: { a: @user.id }}), create(:moderator_user)
        assert_response 422
      end

      should "return 422 for a search[user_name] param that is an array or hash" do
        get_auth user_actions_path(search: { user_name: [@user.name] }), create(:moderator_user)
        assert_response 422

        get_auth user_actions_path(search: { user_name: { a: @user.name }}), create(:moderator_user)
        assert_response 422
      end
    end
  end
end
