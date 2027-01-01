require "test_helper"

class UserNameChangeRequestsControllerTest < ActionDispatch::IntegrationTest
  context "The user name change requests controller" do
    setup do
      @user = create(:member_user)
      @admin = create(:admin_user)
    end

    context "new action" do
      should "return 404 for a user that doesn't exist" do
        get_auth new_user_name_change_request_path(user_name_change_request: { user_id: 0 }), create(:moderator_user), reauthenticate: true
        assert_response 404
      end

      should "default to the current user if the user_id is blank" do
        get_auth new_user_name_change_request_path(user_name_change_request: { user_id: "" }), @user, reauthenticate: true
        assert_response :success
        assert_select "input[name='user_name_change_request[user_id]'][value='#{@user.id}']"
      end

      should "redirect to the confirm password page if the user hasn't recently authenticated" do
        login_as(@user)
        travel_to 2.hours.from_now do
          get new_user_name_change_request_path
        end

        assert_redirected_to confirm_password_session_path(url: new_user_name_change_request_path)
      end

      should "let a user with an invalid name confirm their password and then change their name" do
        @user.update_columns(name: "foo__bar") # rubocop:disable Rails/SkipsModelValidations
        login_as(@user)

        get posts_path
        assert_redirected_to change_name_user_path(@user)

        get change_name_user_path(@user)
        assert_redirected_to confirm_password_session_path(url: change_name_user_path(@user))

        get confirm_password_session_path(url: change_name_user_path(@user))
        assert_response :success

        post reauthenticate_session_path, params: { session: { password: @user.password, url: change_name_user_path(@user) }}
        assert_redirected_to change_name_user_path(@user)

        get change_name_user_path(@user)
        assert_response :success
      end

      should "show the name change form" do
        get_auth change_name_user_path(@user), @user, reauthenticate: true

        assert_response :success
        assert_select "input[name='user_name_change_request[desired_name]']"
      end

      should "render for the current user" do
        get_auth new_user_name_change_request_path, @user, reauthenticate: true

        assert_response :success
        assert_select "h1", text: "Change Name"
        assert_select "input[name='user_name_change_request[user_id]'][value='#{@user.id}']"
      end

      should "render when the current user's name is invalid" do
        @user.update_columns(name: "foo__bar") # rubocop:disable Rails/SkipsModelValidations
        get_auth change_name_user_path(@user), @user, reauthenticate: true

        assert_response :success
        assert_select "p", text: /Current name: foo__bar/
      end

      should "escape the current user's invalid name in the error message" do
        @user.update_columns(name: "foo<bar") # rubocop:disable Rails/SkipsModelValidations
        get_auth change_name_user_path(@user), @user, reauthenticate: true

        assert_response :success
        assert_includes(response.body, "Error: Name can&#39;t contain &#39;&lt;&#39;.")
      end

      should "render for a moderator changing another user's name" do
        get_auth change_name_user_path(@user), create(:moderator_user), reauthenticate: true

        assert_response :success
        assert_select "h1", text: "Change Name: #{@user.pretty_name}"
        assert_select "input[name='user_name_change_request[user_id]'][value='#{@user.id}']"
      end

      should "not render for a regular user changing another user's name" do
        get_auth change_name_user_path(@user), create(:user), reauthenticate: true

        assert_response 403
      end

      should "return 400 for an id param that is an array or hash" do
        get_auth new_user_name_change_request_path(id: [@user.id]), @user, reauthenticate: true
        assert_response 400

        get_auth new_user_name_change_request_path(id: { a: @user.id }), @user, reauthenticate: true
        assert_response 400
      end
    end

    context "create action" do
      should "return 403 for a user_id param that isn't a string or integer" do
        post_auth user_name_change_requests_path, @user, reauthenticate: true, params: { user_name_change_request: { user_id: [@user.id], desired_name: "zun" }}

        assert_response 403
        assert_not_equal("zun", @user.reload.name)
      end

      should "redirect to the confirm password page if the user hasn't recently authenticated" do
        login_as(@user)
        travel_to 2.hours.from_now do
          post user_name_change_requests_path, params: { user_name_change_request: { user_id: @user.id, desired_name: "zun" }}
        end

        assert_redirected_to confirm_password_session_path(url: user_name_change_requests_path)
        assert_not_equal("zun", @user.reload.name)
      end

      should "return 404 for a user ID that isn't a whole number" do
        post_auth user_name_change_requests_path, @user, reauthenticate: true, params: { user_name_change_request: { user_id: "#{@user.id}abc", desired_name: "zun" }}

        assert_response 404
        assert_not_equal("zun", @user.reload.name)
      end

      should "redirect to the confirm password page for a request using an API key" do
        api_key = create(:api_key, user: @user)
        post user_name_change_requests_path, as: :json, params: { user_name_change_request: { user_id: @user.id, desired_name: "zun" }}, headers: { HTTP_AUTHORIZATION: "Basic #{::Base64.strict_encode64("#{@user.name}:#{api_key.key}")}" }

        assert_redirected_to confirm_password_session_path(url: user_name_change_requests_path)
        assert_not_equal("zun", @user.reload.name)
      end

      should "work for a user changing their own name" do
        post_auth user_name_change_requests_path, @user, params: { user_name_change_request: { user_id: @user.id, desired_name: "zun" }}, reauthenticate: true

        assert_redirected_to @user
        assert_equal("zun", @user.reload.name)

        assert_equal(0, ModAction.user_name_change.count)
        assert_equal(0, @user.dmails.received.count)
      end

      should "work for a moderator changing a regular user's name" do
        @user = create(:user, name: "bkub")
        @mod = create(:moderator_user)
        post_auth user_name_change_requests_path, @mod, params: { user_name_change_request: { user_id: @user.id, desired_name: "zun" }}, reauthenticate: true

        assert_redirected_to @user
        assert_equal("zun", @user.reload.name)

        assert_equal("user_name_change", ModAction.last.category)
        assert_equal(@mod, ModAction.last.creator)
        assert_equal(@user, ModAction.last.subject)
        assert_equal("changed user ##{@user.id}'s name from bkub to zun", ModAction.last.description)

        assert_equal(1, @user.dmails.received.count)
        assert_equal("Your username has been changed", @user.dmails.received.last.title)
        assert_no_enqueued_emails
      end

      should "fail if the new name is invalid" do
        assert_no_changes(-> { @user.reload.name }) do
          post_auth user_name_change_requests_path, @user, params: { user_name_change_request: { user_id: @user.id, desired_name: "foo__bar" }}, reauthenticate: true

          assert_response :success
        end
      end

      should "fail for a regular user trying to change another user's name" do
        @user = create(:user, name: "bkub")
        post_auth user_name_change_requests_path, create(:builder_user), params: { user_name_change_request: { user_id: @user.id, desired_name: "zun" }}, reauthenticate: true

        assert_response 403
        assert_equal("bkub", @user.reload.name)
      end

      should "fail for a regular user with an invalid name trying to change another user's name" do
        @user = create(:user, name: "bkub")
        @user.update_columns(name: "foo__bar") # rubocop:disable Rails/SkipsModelValidations
        @another_user = create(:builder_user, name: "not_zun")
        post_auth user_name_change_requests_path, @another_user, params: { user_name_change_request: { user_id: @user.id, desired_name: "zun" }}, reauthenticate: true

        assert_response 403
        assert_equal("foo__bar", @user.reload.name)
        assert_equal("not_zun", @another_user.reload.name)
      end

      should "fail for a moderator trying to change the name of someone above Builder level" do
        @user = create(:moderator_user, name: "bob")
        post_auth user_name_change_requests_path, create(:moderator_user), params: { user_name_change_request: { user_id: @user.id, desired_name: "zun" }}, reauthenticate: true

        assert_response 403
        assert_equal("bob", @user.reload.name)
      end

      should "fail for a banned user trying to change their own name" do
        @banned = create(:banned_user, name: "sockpuppet")
        post_auth user_name_change_requests_path, @banned, params: { user_name_change_request: { user_id: @banned.id, desired_name: "zun" }}, reauthenticate: true

        assert_response 403
        assert_equal("sockpuppet", @banned.reload.name)
      end

      should "fail for a restricted user trying to change their own name" do
        @restricted = create(:restricted_user, name: "sockpuppet")
        post_auth user_name_change_requests_path, @restricted, params: { user_name_change_request: { user_id: @restricted.id, desired_name: "zun" }}, reauthenticate: true

        assert_response 403
        assert_equal("sockpuppet", @restricted.reload.name)
      end

      should "allow a banned user with an invalid name to change their own name" do
        @banned = create(:banned_user, name: "sockpuppet")
        @banned.update_columns(name: "foo__bar") # rubocop:disable Rails/SkipsModelValidations
        post_auth user_name_change_requests_path, @banned, params: { user_name_change_request: { user_id: @banned.id, desired_name: "zun" }}, reauthenticate: true

        assert_redirected_to @banned
        assert_equal("zun", @banned.reload.name)
      end

      should "allow a restricted user with an invalid name to change their own name" do
        @restricted = create(:restricted_user, name: "sockpuppet")
        @restricted.update_columns(name: "foo__bar") # rubocop:disable Rails/SkipsModelValidations
        post_auth user_name_change_requests_path, @restricted, params: { user_name_change_request: { user_id: @restricted.id, desired_name: "zun" }}, reauthenticate: true

        assert_redirected_to @restricted
        assert_equal("zun", @restricted.reload.name)
      end

      should "show the form again with the new name and an error when a user changes their name twice in a week" do
        user = create(:user, name: "alice")
        post_auth user_name_change_requests_path, user, params: { user_name_change_request: { user_id: user.id, desired_name: "alice2" }}, reauthenticate: true
        assert_redirected_to user

        post_auth user_name_change_requests_path, user, params: { user_name_change_request: { user_id: user.id, desired_name: "alice3" }}, reauthenticate: true
        assert_response :success
        assert_select "#user_name_change_request_desired_name[value='alice3']"
        assert_select "#a-new", text: /You can only submit one name change request per week/
        assert_equal("alice2", user.reload.name)
      end
    end

    context "show action" do
      setup do
        @change_request = as(@user) { create(:user_name_change_request, user_id: @user.id) }
        @user.update!(is_deleted: true)
      end

      should "show the old and new names" do
        get_auth user_name_change_request_path(@change_request), @admin

        assert_response :success
        assert_select "td", text: "#{@change_request.original_name} -> #{@change_request.desired_name}"
      end

      should "show a deleted user's name change to moderators" do
        get_auth user_name_change_request_path(@change_request), create(:moderator_user)

        assert_response :success
        assert_select "strong", text: @change_request.desired_name
      end

      should "not show name changes to anonymous users" do
        @user.update!(is_deleted: false)
        get user_name_change_request_path(@change_request)

        assert_response 403
      end

      context "when the current user is not an admin, doesn't own the request, and the other user is deleted" do
        should "fail" do
          @another_user = create(:user)
          get_auth user_name_change_request_path(@change_request), @another_user
          assert_response 403
        end
      end
    end

    context "index action" do
      should "allows members to see name changes" do
        create(:user_name_change_request)
        get_auth user_name_change_requests_path, @user

        assert_response :success
        assert_select "table tbody tr", 1
      end

      should "not allow anonymous users to see name changes" do
        create(:user_name_change_request)
        get user_name_change_requests_path

        assert_response 403
      end

      context "for a deleted user's name change" do
        setup do
          @deleted_user = create(:user)
          @change_request = create(:user_name_change_request, user: @deleted_user)
          @deleted_user.update!(is_deleted: true)
        end

        context "as a member" do
          should respond_to_search.as_user { @user }.with { [] }
        end

        context "as a moderator" do
          should respond_to_search.as_user { create(:moderator_user) }.with { @change_request }
        end
      end

      context "searching" do
        setup do
          travel_to(8.days.ago) do
            @user_name_change_request1 = create(:user_name_change_request, user: @user, original_name: "provence", desired_name: "provence2")
          end
          @user_name_change_request2 = create(:user_name_change_request, user: @user, original_name: "provence2", desired_name: "provence")
          @user2 = create(:user)
        end

        should respond_to_search(user_name: "Provence").as_user { @user2 }.with { [@user_name_change_request2, @user_name_change_request1] }
        should respond_to_search(old_name: "Provence").as_user { @user2 }.with { @user_name_change_request1 }
        should respond_to_search(new_name: "Provence").as_user { @user2 }.with { @user_name_change_request2 }

        context "names with special characters" do
          setup do
            @user = create(:user, name: "てはいさ")
            travel_to(8.days.ago) do
              @user_name_change_request1 = create(:user_name_change_request, user: @user, original_name: "てはいさ", desired_name: "𛁴𛂣𛀈𛁂")
            end
            @user_name_change_request2 = create(:user_name_change_request, user: @user, original_name: "𛁴𛂣𛀈𛁂", desired_name: "FOO_BAR")
          end

          should respond_to_search(user_name: "foo_bar").as_user { @user2 }.with { [@user_name_change_request2, @user_name_change_request1] }
          should respond_to_search(new_name: "𛁴𛂣𛀈𛁂").as_user { @user2 }.with { @user_name_change_request1 }
          should respond_to_search(new_name: "foo bar").as_user { @user2 }.with { @user_name_change_request2 }
        end
      end
    end
  end
end
