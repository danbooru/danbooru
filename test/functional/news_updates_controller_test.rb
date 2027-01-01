require "test_helper"

class NewsUpdatesControllerTest < ActionDispatch::IntegrationTest
  context "the news updates controller" do
    setup do
      @admin = create(:admin_user)
    end

    context "index action" do
      should "list the news updates for an admin" do
        create(:news_update)
        get_auth news_updates_path, @admin

        assert_response :success
        assert_select "#news-update-#{NewsUpdate.last.id} .prose", text: NewsUpdate.last.message
      end

      should "not show a news update as expired in its last hour when daylight saving time started while it was up" do
        travel_to(Time.utc(2020, 3, 12, 11, 30))
        create(:news_update, created_at: Time.utc(2020, 3, 5, 12), duration: 7.days)
        get_auth news_updates_path, create(:admin_user, time_zone: "Eastern Time (US & Canada)")

        assert_response :success
        assert_select "td", text: "Active"
      end

      should "not render for a regular user" do
        get_auth news_updates_path, create(:user)
        assert_response 403
      end
    end

    context "show action" do
      should "render for an admin" do
        @news_update = create(:news_update)
        get_auth news_update_path(@news_update), @admin

        assert_redirected_to news_updates_path(search: { id: @news_update.id })
      end

      should "not render for a regular user" do
        @news_update = create(:news_update)
        get_auth news_update_path(@news_update), create(:user)

        assert_response 403
      end
    end

    context "new action" do
      should "render for an admin" do
        get_auth new_news_update_path, @admin

        assert_response :success
        assert_select "input[name='news_update[message]']"
        assert_select "select[name='news_update[duration]']"
      end

      should "not render for a regular user" do
        get_auth new_news_update_path, create(:user)
        assert_response 403
      end
    end

    context "edit action" do
      should "render for an admin" do
        @news_update = create(:news_update, creator: @admin)
        get_auth edit_news_update_path(@news_update), @admin

        assert_response :success
        assert_select "input[name='news_update[message]'][value='#{@news_update.message}']"
      end

      should "select the news update's duration when it was given in seconds" do
        post_auth news_updates_path, @admin, params: { news_update: { message: "foo", duration: 1_209_600 }}, as: :json
        assert_equal(14.days, NewsUpdate.last.duration)

        get_auth edit_news_update_path(NewsUpdate.last), @admin
        assert_select "select[name='news_update[duration]'] option[selected]", count: 1, text: "14 days"
      end

      should "not render for a regular user" do
        @news_update = create(:news_update, creator: @admin)
        get_auth edit_news_update_path(@news_update), create(:user)

        assert_response 403
      end
    end

    context "update action" do
      should "keep a duration that isn't in the menu" do
        @news_update = build(:news_update, creator: @admin, updater: @admin, duration: 10.days)
        @news_update.save!(validate: false)

        get_auth edit_news_update_path(@news_update), @admin
        assert_select "select[name='news_update[duration]'] option[selected]", count: 1, text: "10 days"

        put_auth news_update_path(@news_update), @admin, params: { news_update: { message: "zzz", duration: "P10D" }}
        assert_redirected_to(news_updates_path)
        assert_equal("zzz", @news_update.reload.message)
        assert_equal(10.days, @news_update.duration)
      end

      should "work for an admin" do
        @news_update = create(:news_update, creator: @admin)
        @other_admin = create(:admin_user)
        put_auth news_update_path(@news_update), @other_admin, params: { news_update: { message: "zzz" }}

        assert_redirected_to(news_updates_path)
        assert_equal(@admin, @news_update.reload.creator)
        assert_equal(@other_admin, @news_update.updater)
        assert_equal(true, @news_update.mod_actions.news_update_update.exists?)

        get_auth posts_path, @admin
        assert_select "#news-updates > div", count: 1, text: "zzz"
      end

      should "log a mod action when only the duration is changed" do
        @news_update = create(:news_update, creator: @admin)
        put_auth news_update_path(@news_update), @admin, params: { news_update: { duration: "P2D" }}

        assert_redirected_to(news_updates_path)
        assert_equal(true, @news_update.mod_actions.news_update_update.exists?)
      end

      should "not extend an expired news update while another one is active" do
        @news_update = create(:news_update, created_at: 10.days.ago)
        create(:news_update)
        put_auth news_update_path(@news_update), @admin, params: { news_update: { duration: "P14D" }}, as: :json

        assert_response 422
        assert_equal(["Can't have more than one active news update at a time"], response.parsed_body.dig("errors", "base"))
        assert_equal(7.days, @news_update.reload.duration)
      end

      should "let an expired news update be edited while another one is active" do
        expired_news = create(:news_update, creator: @admin, created_at: 20.days.ago, duration: 14.days, message: "old")
        create(:news_update, creator: @admin, message: "current")
        put_auth news_update_path(expired_news), @admin, params: { news_update: { message: "fixed typo" }}

        assert_redirected_to(news_updates_path)
        assert_equal("fixed typo", expired_news.reload.message)

        get_auth posts_path, @admin
        assert_select "#news-updates > div", count: 1, text: "current"
      end

      should "return 422 for a news update when the duration isn't in the list" do
        put_auth news_update_path(create(:news_update), format: :json), create(:admin_user), params: { news_update: { duration: 3 }}, as: :json

        assert_response 422
        assert_equal(["is not a valid duration"], response.parsed_body.dig("errors", "duration"))
      end

      should "not work for a regular user" do
        @news_update = create(:news_update)
        put_auth news_update_path(@news_update), create(:user), params: { news_update: { message: "zzz" }}

        assert_response 403
      end
    end

    context "create action" do
      should "set the duration" do
        post_auth news_updates_path, @admin, params: { news_update: { message: "foo", duration: "P2D" }}

        assert_redirected_to(news_updates_path)
        assert_equal(2.days, NewsUpdate.last.duration)
      end

      should "return an error for an invalid duration" do
        assert_no_difference("NewsUpdate.count") do
          post_auth news_updates_path, @admin, params: { news_update: { message: "foo", duration: true }}, as: :json
          assert_response 422
          assert_equal(["is not a valid duration"], response.parsed_body.dig("errors", "duration"))

          post_auth news_updates_path, @admin, params: { news_update: { message: "foo", duration: "foo" }}
          assert_response :success
          assert_match(/is not a valid duration/, response.body)
        end
      end

      should "return an error for a missing message" do
        assert_no_difference("NewsUpdate.count") do
          post_auth news_updates_path, @admin, params: { news_update: { duration: "P1D" }}, as: :json
        end

        assert_response 422
      end

      should "keep the message and duration in the form after a validation error" do
        message = "a" * 281
        post_auth news_updates_path, @admin, params: { news_update: { message: message, duration: "P7D" }}

        assert_response :success
        assert_match(/is too long/, response.body)
        assert_select "input[name='news_update[message]'][value='#{message}']"
        assert_select "select[name='news_update[duration]'] option[selected]", count: 1, text: "7 days"
        assert_equal(0, NewsUpdate.count)
      end

      should "work for an admin" do
        assert_difference("NewsUpdate.active.count") do
          post_auth news_updates_path, @admin, params: { news_update: { message: "zzz" }}
        end

        assert_redirected_to(news_updates_path)
        @news_update = NewsUpdate.last
        assert_equal(@admin, @news_update.creator)
        assert_equal(@admin, @news_update.updater)
        assert_equal(true, @news_update.mod_actions.news_update_create.exists?)

        get_auth posts_path, @admin
        assert_select "#news-updates > div", count: 1, text: "zzz"
      end

      should "not work for a regular user" do
        post_auth news_updates_path, create(:user), params: { news_update: { message: "zzz" }}
        assert_response 403
      end
    end

    context "delete action" do
      should "delete the news update" do
        @news_update = create(:news_update, creator: @admin)
        @other_admin = create(:admin_user)

        assert_difference("NewsUpdate.active.count", -1) do
          delete_auth news_update_path(@news_update), @other_admin
        end

        assert_redirected_to(news_updates_path)
        assert_equal(@admin, @news_update.reload.creator)
        assert_equal(@other_admin, @news_update.updater)
        assert_equal(true, @news_update.mod_actions.news_update_delete.exists?)

        get_auth posts_path, @admin
        assert_select "#news-updates > div", count: 0
      end

      should "not work for a regular user" do
        @news_update = create(:news_update)
        delete_auth news_update_path(@news_update), create(:user)

        assert_response 403
      end
    end

    context "undelete action" do
      should "work for an admin" do
        @news_update = create(:news_update, creator: @admin, is_deleted: true)
        @other_admin = create(:admin_user)

        put_auth news_update_path(@news_update), @other_admin, params: { news_update: { is_deleted: false }}

        assert_redirected_to(news_updates_path)
        assert_equal(@admin, @news_update.reload.creator)
        assert_equal(@other_admin, @news_update.updater)
        assert_equal(true, @news_update.mod_actions.news_update_undelete.exists?)

        get_auth posts_path, @admin
        assert_select "#news-updates > div", count: 1, text: @news_update.message
      end

      should "not work while another news update is active" do
        @news_update = create(:news_update, is_deleted: true)
        create(:news_update)
        put_auth news_update_path(@news_update), @admin, params: { news_update: { is_deleted: false }}

        assert_response :success
        assert_equal(true, @news_update.reload.is_deleted?)
      end

      should "not work for a regular user" do
        @news_update = create(:news_update)
        put_auth news_update_path(@news_update), create(:user), params: { news_update: { is_deleted: false }}

        assert_response 403
      end
    end
  end
end
