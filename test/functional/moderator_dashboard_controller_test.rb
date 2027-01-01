require "test_helper"

class ModeratorDashboardControllerTest < ActionDispatch::IntegrationTest
  context "The moderator dashboard controller" do
    context "show action" do
      setup do
        @user = create(:user)
        @admin = create(:admin_user)
        @mod_action = create(:mod_action)
        @feedback = create(:user_feedback)
        @wiki_page = as(@user) { create(:wiki_page) }
        @post = as(@user) { create(:post) }
        @note = as(@user) { create(:note, post: @post) }
        @artist = as(@user) { create(:artist) }
        @comment = as(@user) { create(:comment, post: @post) }
        @comment_vote = create(:comment_vote, score: -1, comment: @comment)
      end

      should "show recent feedback and mod actions" do
        get_auth moderator_dashboard_path, @admin

        assert_response :success
        assert_select "h1", text: "Moderator Dashboard"
        assert_select "td a", text: @feedback.user.pretty_name
        assert_select "td a", text: @mod_action.creator.pretty_name
      end

      should "count the recent uploads and edits of each user" do
        uploader = create(:user)
        create_list(:post, 2, uploader: uploader)
        travel_to(8.days.ago) { create(:post, uploader: uploader) }

        editor = create(:user)
        as(editor) do
          create_list(:note, 2)
          create_list(:wiki_page, 3)
          create_list(:artist, 4)
        end

        get_auth moderator_dashboard_path, @admin

        assert_response :success
        assert_select "a[href='#{posts_path(tags: "user:#{uploader.name}")}']", text: "2"
        assert_select "a[href='#{note_versions_path(search: { updater_id: editor.id })}']", text: "2"
        assert_select "a[href='#{wiki_page_versions_path(search: { updater_id: editor.id })}']", text: "3"
        assert_select "a[href='#{artist_versions_path(search: { updater_id: editor.id })}']", text: "4"
      end

      should "only show comments with at least three recent votes and a negative score" do
        downvoted_comment = create(:comment, post: @post, body: "downvoted comment")
        create_list(:comment_vote, 3, score: -1, comment: downvoted_comment)

        upvoted_comment = create(:comment, post: @post, body: "upvoted comment")
        create_list(:comment_vote, 3, score: 1, comment: upvoted_comment)

        get_auth moderator_dashboard_path, @admin

        assert_response :success
        assert_select "td", text: "downvoted comment"
        assert_select "td", text: "upvoted comment", count: 0
        assert_select "a[href='#{comment_path(@comment)}']", count: 0
      end

      should "highlight the Dashboard link in the navbar" do
        get_auth moderator_dashboard_path, @admin

        assert_select "#nav-dashboard.current"
        assert_select "#nav-more.current", count: 0
      end

      should "filter by date and user level" do
        builder = create(:builder_user)
        travel_to(3.days.ago) { as(builder) { create(:wiki_page) } }
        builder_edits = "a[href='#{wiki_page_versions_path(search: { updater_id: builder.id })}']"

        get_auth moderator_dashboard_path, @admin
        assert_response :success
        assert_select builder_edits, count: 0

        get_auth moderator_dashboard_path, @admin, params: { search: { max_level: User::Levels::BUILDER }}
        assert_response :success
        assert_select builder_edits, text: "1"

        get_auth moderator_dashboard_path, @admin, params: { search: { min_date: 1.day.ago.to_date, max_level: User::Levels::BUILDER }}
        assert_response :success
        assert_select builder_edits, count: 0
      end

      should "start the min date at midnight in the user's time zone" do
        user = create(:user, time_zone: "Tokyo")
        zone = Time.find_zone!("Tokyo")
        before = create(:user)
        before_comment = create(:comment, post: @post)
        after = create(:user)
        after_comment = create(:comment, post: @post)

        travel_to(zone.local(2099, 5, 31, 23, 30)) do
          create(:post, uploader: before)
          as(before) { create(:note, post: @post) }
          as(before) { create(:wiki_page) }
          as(before) { create(:artist) }
          create_list(:comment_vote, 3, score: -1, comment: before_comment)
        end

        travel_to(zone.local(2099, 6, 1)) do
          create(:post, uploader: after)
          as(after) { create(:note, post: @post) }
          as(after) { create(:wiki_page) }
          as(after) { create(:artist) }
          create_list(:comment_vote, 3, score: -1, comment: after_comment)
        end

        Time.use_zone(Time.zone_default) do # Restore the time zone after the request changes it.
          get_auth moderator_dashboard_path(search: { min_date: "2099-06-01" }), user
        end

        assert_response :success
        assert_select "a[href=?]", user_path(before), count: 0
        assert_select "a[href=?]", comment_path(before_comment), count: 0
        assert_select "a[href=?]", posts_path(tags: "user:#{after.name}"), text: "1"
        assert_select "a[href=?]", note_versions_path(search: { updater_id: after.id }), text: "1"
        assert_select "a[href=?]", wiki_page_versions_path(search: { updater_id: after.id }), text: "1"
        assert_select "a[href=?]", artist_versions_path(search: { updater_id: after.id }), text: "1"
        assert_select "a[href=?]", comment_path(after_comment)
      end

      should "work for the earliest possible min date in time zones ahead of UTC" do
        Time.use_zone(Time.zone_default) do # Restore the time zone after the request changes it.
          get_auth moderator_dashboard_path(search: { min_date: "0001-01-01" }), create(:user, time_zone: "Tokyo")
        end

        assert_response :success
      end

      should "return an error for invalid search params" do
        get_auth moderator_dashboard_path, @admin, params: { search: { max_level: [20] }}
        assert_response 400

        get_auth moderator_dashboard_path, @admin, params: { search: { min_date: ["2020-01-01"] }}
        assert_response 400

        get_auth moderator_dashboard_path, @admin, params: { search: { min_date: "abc" }}
        assert_response 422
      end

      should "ignore unknown search params" do
        get_auth moderator_dashboard_path, @admin, params: { search: { foo: "x" }}
        assert_response :success
      end

      should "not show moderator-only mod actions to members" do
        create(:mod_action, category: "email_address_update", description: "changed email for secret_user_name")

        get_auth moderator_dashboard_path, @user
        assert_response :success
        assert_no_match(/secret_user_name/, response.body)

        get_auth moderator_dashboard_path, @admin
        assert_match(/secret_user_name/, response.body)
      end

      should "not count banned artist edits for anonymous users" do
        @banned_editor = create(:user)
        as(@banned_editor) { create(:artist, is_banned: true) }

        get moderator_dashboard_path
        assert_response :success
        assert_select "a[href=?]", artist_versions_path(search: { updater_id: @banned_editor.id }), count: 0

        get_auth moderator_dashboard_path, @user
        assert_response :success
        assert_select "a[href=?]", artist_versions_path(search: { updater_id: @banned_editor.id }), count: 1
      end

      should "not show deleted comments to non-moderators" do
        @deleted_comment = as(@user) { create(:comment, post: @post, body: "secret_comment_body", is_deleted: true) }
        create_list(:comment_vote, 3, score: -1, comment: @deleted_comment)

        get moderator_dashboard_path
        assert_response :success
        assert_no_match(/secret_comment_body/, response.body)

        get_auth moderator_dashboard_path, @user
        assert_response :success
        assert_no_match(/secret_comment_body/, response.body)

        get_auth moderator_dashboard_path, @admin
        assert_response :success
        assert_match(/secret_comment_body/, response.body)
      end

      should "use the default min date when it's blank" do
        get_auth moderator_dashboard_path(search: { min_date: "", max_level: 20 }), create(:admin_user)
        assert_redirected_to moderator_dashboard_path(search: { max_level: 20 })

        follow_redirect!
        assert_response :success
        assert_select "input[name='search[min_date]'][value='#{1.week.ago.to_date}']"
      end
    end
  end
end
