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
        get_auth user_actions_path(limit: 1000), create(:superadmin_user), reauthenticate: true
        assert_response :success
      end

      should "render for an admin" do
        get_auth user_actions_path(limit: 1000), create(:admin_user), reauthenticate: true
        assert_response :success
      end

      should "render for a mod" do
        get_auth user_actions_path(limit: 1000), create(:moderator_user), reauthenticate: true
        assert_response :success
      end

      should "only show dmails to moderators if they were reported or sent by the moderator" do
        moderator = create(:moderator_user)
        own_dmail = create(:dmail, owner: moderator, from: moderator, to: @user)
        private_dmail = create(:dmail, owner: @user, from: @user, to: create(:user))
        reported_dmail = create(:dmail, owner: @user, from: @user, to: create(:user))
        create(:moderation_report, model: reported_dmail)

        get_auth user_actions_path(limit: 1000), moderator, as: :json, reauthenticate: true

        assert_response :success
        dmail_ids = response.parsed_body.select { it["model_type"] == "Dmail" }.pluck("model_id")
        assert_includes(dmail_ids, own_dmail.id)
        assert_includes(dmail_ids, reported_dmail.id)
        assert_not_includes(dmail_ids, private_dmail.id)
      end

      should "not list received dmails as actions of the sender" do
        moderator = create(:moderator_user)
        sent_dmail = create(:dmail, owner: moderator, from: moderator, to: @user)
        received_dmail = create(:dmail, owner: moderator, from: @user, to: moderator)

        get_auth user_actions_path(search: { model_type: "Dmail" }), moderator, as: :json, reauthenticate: true
        assert_response :success
        assert_equal([sent_dmail.id], response.parsed_body.pluck("model_id") & [sent_dmail.id, received_dmail.id])
      end

      should "list the oldest actions first when ordering by event_at_asc" do
        get_auth user_actions_path(search: { order: "event_at_asc" }, limit: 1000), create(:moderator_user), as: :json, reauthenticate: true

        assert_response :success
        assert_operator(response.parsed_body.size, :>, 1)
        assert_equal(response.parsed_body.pluck("event_at").sort, response.parsed_body.pluck("event_at"))
      end

      should "fail for a normal user" do
        get_auth user_actions_path(limit: 1000), create(:user), reauthenticate: true
        assert_response 403
      end

      should "fail for an anonymous user" do
        get user_actions_path
        assert_response 403
      end

      should "require moderators to confirm their password" do
        mod = create(:moderator_user)

        get_auth user_actions_path, mod
        assert_redirected_to confirm_password_session_path(url: user_actions_path)

        get_auth user_user_actions_path(@user, format: :json), mod
        assert_redirected_to confirm_password_session_path(url: user_user_actions_path(@user, format: :json))
      end

      should "not work with an API key" do
        mod = create(:moderator_user)
        api_key = create(:api_key, user: mod, permitted_ip_addresses: ["5.6.7.8"])

        get user_actions_path(format: :json), headers: { REMOTE_ADDR: "5.6.7.8", HTTP_AUTHORIZATION: "Basic #{::Base64.strict_encode64("#{mod.name}:#{api_key.key}")}" }
        assert_redirected_to confirm_password_session_path(url: user_actions_path(format: :json))
      end

      should "not return more than 100 actions per page" do
        event_attributes = create(:user_event, user: @user).attributes.except("id")
        UserEvent.insert_all!(Array.new(100) { event_attributes }) # rubocop:disable Rails/SkipsModelValidations

        get_auth user_actions_path(limit: 1000), create(:moderator_user), as: :json, reauthenticate: true

        assert_response :success
        assert_equal(100, response.parsed_body.size)
      end

      should "be rate limited" do
        get_auth user_actions_path(format: :json), create(:moderator_user), reauthenticate: true
        assert_response :success
        assert_rate_limit("user_actions:index", per_minute: 6, burst: 30)
      end

      should "only show the actions of a single user when filtering on a user" do
        comment = create(:comment, creator: @user)
        other_comment = create(:comment)
        get_auth user_actions_path(user_id: @user.id, limit: 1000), create(:moderator_user), reauthenticate: true

        assert_response :success
        assert_select "a[href='#{comment_path(comment)}']", text: "commented"
        assert_select "a[href='#{comment_path(other_comment)}']", count: 0
      end

      should "find no user actions for a user that doesn't exist" do
        admin = create(:admin_user)
        comment = create(:comment)

        get_auth user_actions_path(search: { user_name: comment.creator.name }), admin, reauthenticate: true, as: :json
        assert_includes(response.parsed_body.pluck("model_type"), "Comment")

        get_auth user_actions_path(search: { user_name: "does_not_exist" }), admin, reauthenticate: true, as: :json
        assert_response :success
        assert_equal([], response.parsed_body)

        get_auth user_actions_path(search: { user_name: "does_not_exist" }), admin, reauthenticate: true
        assert_response :success
        assert_select "tbody tr", count: 0
      end

      should "render for /user/:id/actions" do
        get_auth user_user_actions_path(@user, limit: 1000), create(:moderator_user), reauthenticate: true

        assert_response :success
        assert_select "h1", text: "User Actions: #{@user.pretty_name}"
      end

      should "keep the user in the URL when clicking a category" do
        user = create(:user)
        create(:post_appeal, creator: user)
        get_auth user_user_actions_path(user), create(:moderator_user), reauthenticate: true

        assert_response :success
        assert_select "td.category-column a[href='#{user_user_actions_path(user, search: { model_type: "PostAppeal" })}']", text: "Post Appeal"
      end

      should "link saved searches to their search" do
        saved_search = create(:saved_search, query: "touhou solo", user: create(:moderator_user))
        get_auth user_user_actions_path(saved_search.user), saved_search.user, reauthenticate: true

        assert_response :success
        assert_select "a[href='#{posts_path(tags: "touhou solo")}']", text: "touhou solo"
      end

      should "return the full date and time of each event" do
        comment = travel_to(Time.zone.parse("2025-06-15 12:34:56")) { create(:comment) }

        get_auth user_user_actions_path(comment.creator, format: :json), create(:moderator_user), reauthenticate: true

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
          get_auth user_actions_path(format: :json, search: { model_type: "PostFlag" }), @mod, reauthenticate: true

          assert_response :success
          assert_not_includes(response.parsed_body.pluck("model_id"), @own_flag.id)
          assert_includes(response.parsed_body.pluck("model_id"), @other_flag.id)
          assert_includes(response.parsed_body.pluck("model_id"), @mod_flag.id)
        end

        should "not show flags by other users when filtering by the flagger" do
          get_auth user_actions_path(format: :json, search: { user_id: @flagger.id, model_type: "PostFlag" }), @mod, reauthenticate: true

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
          get_auth user_actions_path(search: { model_type: "BulkUpdateRequest", user_id: @admin.id }), @mod, reauthenticate: true

          assert_response :success
          assert_not_includes(response.body, "Secret admin topic")
        end

        should "show the topic title to an admin" do
          get_auth user_actions_path(search: { model_type: "BulkUpdateRequest", user_id: @admin.id }), @admin, reauthenticate: true

          assert_response :success
          assert_includes(response.body, "Secret admin topic")
        end

        should "render when the BUR has no forum topic" do
          @bur.update!(forum_topic: nil, forum_post: nil)
          get_auth user_actions_path(search: { model_type: "BulkUpdateRequest", user_id: @admin.id }), @admin, reauthenticate: true

          assert_response :success
          assert_select "td", text: "#{@admin.pretty_name} created a new BUR."
          assert_select "a[href='#{bulk_update_request_path(@bur)}']", text: "new BUR"
        end
      end

      should "return 400 for a user_id param that is an array or hash" do
        get_auth user_actions_path(user_id: [@user.id]), create(:moderator_user), reauthenticate: true
        assert_response 400

        get_auth user_actions_path(user_id: { a: @user.id }), create(:moderator_user), reauthenticate: true
        assert_response 400
      end

      should "search for a list of user IDs" do
        user1 = create(:comment).creator
        user2 = create(:comment).creator
        create(:comment)

        get_auth user_actions_path(search: { user_id: "#{user1.id},#{user2.id}", model_type: "Comment" }), create(:moderator_user), as: :json, reauthenticate: true
        assert_response :success
        assert_equal([user1.id, user2.id].sort, response.parsed_body.pluck("user_id").sort)
      end

      should "return 422 for a search[user_id] param that is an array or hash" do
        get_auth user_actions_path(search: { user_id: [@user.id] }), create(:moderator_user), reauthenticate: true
        assert_response 422

        get_auth user_actions_path(search: { user_id: { a: @user.id }}), create(:moderator_user), reauthenticate: true
        assert_response 422
      end

      should "return 422 for a search[user_name] param that is an array or hash" do
        get_auth user_actions_path(search: { user_name: [@user.name] }), create(:moderator_user), reauthenticate: true
        assert_response 422

        get_auth user_actions_path(search: { user_name: { a: @user.name }}), create(:moderator_user), reauthenticate: true
        assert_response 422
      end

      should "not list actions on an expunged post" do
        user = create(:user)
        post = create(:post_with_file, uploader: user)
        as(user) do
          create(:note, post: post)
          create(:artist_commentary, post: post)
        end
        comment = create(:comment, post: post, creator: user)
        create(:comment_vote, comment: comment, user: user)
        create(:moderation_report, model: comment, creator: user)
        create(:post_vote, post: post, user: user)
        admin = create(:admin_user)

        get_auth user_user_actions_path(user), admin, reauthenticate: true
        assert_response :success
        assert_equal(["Artist Commentary", "Comment", "Comment Vote", "Moderation Report", "Note", "Post", "Post Vote"], css_select("td.category-column a").map(&:text).uniq.sort - ["User"])

        post.expunge!(admin)
        get_auth user_user_actions_path(user), admin, reauthenticate: true
        assert_response :success
        assert_equal(["User"], css_select("td.category-column a").map(&:text).uniq)
      end
    end

    context "index action for a single type of event" do
      setup do
        @mod = create(:moderator_user)
        @user = create(:user)
      end

      should "show the tag that was updated" do
        tag = create(:tag, name: "hatsune_miku")
        version = create(:tag_version, tag: tag, name: tag.name, updater: @user)
        get_auth user_actions_path(search: { model_type: "TagVersion", user_id: @user.id }), @mod, reauthenticate: true

        assert_response :success
        assert_select "td.event-column", text: "#{@user.name} updated the tag hatsune_miku."
        assert_select "td.event-column a[href='#{tag_version_path(version)}']", text: "hatsune_miku"
      end

      should "show what a post was replaced with" do
        replacement = create(:post_replacement, creator: @user, replacement_url: "https://www.example.com/image.jpg")
        get_auth user_actions_path(search: { model_type: "PostReplacement", user_id: @user.id }), @mod, reauthenticate: true

        assert_response :success
        assert_equal(["#{@user.name} replaced post ##{replacement.post_id} with https://www.example.com/image.jpg."], event_descriptions)
      end

      should "show how long bans are" do
        banner = create(:admin_user)
        create(:ban, user: @user, banner: banner, duration: 1.week, reason: "spam.", created_at: 2.weeks.ago)
        create(:ban, user: @user, banner: banner, duration: Ban::FOREVER, reason: "more spam")
        get_auth user_actions_path(search: { model_type: "Ban" }), @mod, reauthenticate: true

        assert_response :success
        assert_equal([
          "#{@user.name} was banned forever by #{banner.name} (more spam).",
          "#{@user.name} was banned for 7 days by #{banner.name} (spam).",
        ], event_descriptions)
      end

      should "show whether votes are upvotes or downvotes" do
        post = create(:post)
        comment = create(:comment, post: post)
        create(:comment_vote, comment: comment, user: @user, score: 1)
        get_auth user_actions_path(search: { model_type: "CommentVote", user_id: @user.id }), @mod, reauthenticate: true
        assert_equal(["#{@user.name} upvoted a comment by #{comment.creator.name} on post ##{post.id}."], event_descriptions)

        voter = create(:user)
        create(:comment_vote, comment: comment, user: voter, score: -1)
        get_auth user_actions_path(search: { model_type: "CommentVote", user_id: voter.id }), @mod, reauthenticate: true
        assert_equal(["#{voter.name} downvoted a comment by #{comment.creator.name} on post ##{post.id}."], event_descriptions)

        create(:post_vote, post: post, user: @mod, score: 1)
        get_auth user_actions_path(search: { model_type: "PostVote", user_id: @mod.id }), @mod, reauthenticate: true
        assert_equal(["#{@mod.name} upvoted post ##{post.id}."], event_descriptions)

        other_mod = create(:moderator_user)
        create(:post_vote, post: post, user: other_mod, score: -1)
        get_auth user_actions_path(search: { model_type: "PostVote", user_id: other_mod.id }), other_mod, reauthenticate: true
        assert_equal(["#{other_mod.name} downvoted post ##{post.id}."], event_descriptions)
      end

      should "only show private favgroups to their creator" do
        create(:favorite_group, creator: @mod, name: "my_private_group", is_public: false)
        create(:favorite_group, creator: @mod, name: "my_public_group")

        get_auth user_actions_path(search: { model_type: "FavoriteGroup" }), @mod, reauthenticate: true
        assert_response :success
        assert_equal(["#{@mod.name} created public favgroup my public group.", "#{@mod.name} created private favgroup my private group."], event_descriptions)

        get_auth user_actions_path(search: { model_type: "FavoriteGroup" }), create(:moderator_user), reauthenticate: true
        assert_response :success
        assert_equal(["#{@mod.name} created public favgroup my public group."], event_descriptions)
      end

      should "show dmails sent by the moderator" do
        dmail = create(:dmail, owner: @mod, from: @mod, to: @user, title: "hello there")
        get_auth user_actions_path(search: { model_type: "Dmail", user_id: @mod.id }), @mod, reauthenticate: true

        assert_response :success
        assert_equal(["#{@mod.name} sent a dmail to #{@user.name} (hello there)."], event_descriptions)
        assert_select "td.event-column a[href='#{dmail_path(dmail)}']", text: "hello there"
      end

      should "show whether forum votes are on a BUR or on a regular post" do
        topic = create(:forum_topic, title: "Tag questions")
        forum_post = create(:forum_post, topic: topic)
        bur = as(@user) { create(:bulk_update_request, user: @user, forum_topic: topic) }
        create(:forum_post_vote, forum_post: forum_post, creator: @user, score: 1, created_at: 1.minute.ago)
        create(:forum_post_vote, forum_post: bur.forum_post, creator: @user, score: -1)
        get_auth user_actions_path(search: { model_type: "ForumPostVote", user_id: @user.id }), @mod, reauthenticate: true

        assert_response :success
        assert_equal(["#{@user.name} downvoted a BUR in topic Tag questions.", "#{@user.name} upvoted a post in topic Tag questions."], event_descriptions)
        assert_select "td.event-column a[href='#{bulk_update_request_path(bur)}']", text: "BUR"
        assert_select "td.event-column a[href='#{forum_post_path(forum_post)}']", text: "post"
      end

      should "show the reason and message of a disapproval" do
        disapproval1 = create(:post_disapproval, user: @user, reason: "poor_quality", message: "bad anatomy.", created_at: 1.minute.ago)
        disapproval2 = create(:post_disapproval, user: @user, reason: "disinterest", message: nil)
        get_auth user_actions_path(search: { model_type: "PostDisapproval" }), @mod, reauthenticate: true

        assert_response :success
        assert_equal([
          "#{@user.name} disapproved post ##{disapproval2.post_id} (disinterest).",
          "#{@user.name} disapproved post ##{disapproval1.post_id} (poor quality: bad anatomy).",
        ], event_descriptions)
      end

      should "show feedback in both the giver's and the receiver's history" do
        feedback = create(:user_feedback, user: @user, creator: @mod, category: "neutral")

        get_auth user_actions_path(search: { model_type: "UserFeedback", user_id: @mod.id }), @mod, reauthenticate: true
        assert_equal(["#{@mod.name} created a neutral feedback for #{@user.name}."], event_descriptions)
        assert_select "td.event-column a[href='#{user_feedback_path(feedback)}']", text: "neutral feedback"

        get_auth user_actions_path(search: { model_type: "UserFeedback", user_id: @user.id }), @mod, reauthenticate: true
        assert_equal(["#{@user.name} received a neutral feedback from #{@mod.name}."], event_descriptions)
      end

      should "show the moderator's own account upgrades" do
        create(:user_upgrade, recipient: @mod, purchaser: @mod, status: "complete", created_at: 3.minutes.ago)
        create(:gift_gold_upgrade, recipient: @user, purchaser: @mod, status: "complete", created_at: 2.minutes.ago)
        create(:gift_gold_upgrade, recipient: @user, purchaser: @mod, status: "refunded", created_at: 1.minute.ago)
        create(:gift_gold_upgrade, recipient: @user, purchaser: @mod, status: "pending")
        get_auth user_actions_path(search: { model_type: "UserUpgrade" }), @mod, reauthenticate: true

        assert_response :success
        assert_equal([
          "#{@mod.name} upgraded #{@user.name} to Gold (refunded).",
          "#{@mod.name} upgraded #{@user.name} to Gold.",
          "#{@mod.name} upgraded to Gold.",
        ], event_descriptions)

        get_auth user_actions_path(search: { model_type: "UserUpgrade" }), create(:moderator_user), reauthenticate: true
        assert_response :success
        assert_equal([], event_descriptions)
      end

      should "show which tag was aliased or implied to which" do
        create(:tag_alias, creator: @user, antecedent_name: "kitten", consequent_name: "cat")
        get_auth user_actions_path(search: { model_type: "TagAlias" }), @mod, reauthenticate: true
        assert_equal(["#{@user.name} aliased kitten to cat."], event_descriptions)

        create(:tag_implication, creator: @user, antecedent_name: "cat_ears", consequent_name: "animal_ears")
        get_auth user_actions_path(search: { model_type: "TagImplication" }), @mod, reauthenticate: true
        assert_equal(["#{@user.name} implied cat ears to animal ears."], event_descriptions)
      end

      should "show who was reported and why" do
        report = create(:moderation_report, creator: @user, reason: "spam")
        get_auth user_actions_path(search: { model_type: "ModerationReport" }), @mod, reauthenticate: true

        assert_response :success
        assert_equal(["#{@user.name} reported a comment by #{report.model.creator.name} (spam)."], event_descriptions)
      end

      should "show the old and new name of a name change" do
        create(:user_name_change_request, user: @user, original_name: "alice", desired_name: "bob")
        get_auth user_actions_path(search: { model_type: "UserNameChangeRequest" }), @mod, reauthenticate: true

        assert_response :success
        assert_equal(["bob changed their name from alice to bob."], event_descriptions)
      end

      should "show the user and link to their history" do
        create(:post_appeal, creator: @user)
        get_auth user_actions_path(search: { model_type: "PostAppeal" }), @mod, reauthenticate: true

        assert_response :success
        assert_select "td.date-column a[href='#{user_path(@user)}']", text: @user.name
        assert_select "td.date-column a[href='#{user_user_actions_path(@user)}']"
      end
    end
  end

  def event_descriptions
    css_select("td.event-column").map { |td| td.text.squish }
  end
end
