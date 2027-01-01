require "test_helper"

class ApiKeysControllerTest < ActionDispatch::IntegrationTest
  context "An api keys controller" do
    setup do
      Danbooru.config.stubs(:api_key_prefix).returns("")
      @user = create(:user)
      @api_key = create(:api_key, user: @user, request: nil)
    end

    context "#index action" do
      should "let a user see their own API keys" do
        get_auth api_keys_path, @user, reauthenticate: true

        assert_response :success
        assert_equal("no-store", response.headers["Cache-Control"])
        assert_select "#api-key-#{@api_key.id}", count: 1
        assert_select "#api-key-#{@api_key.id} code", text: "…#{@api_key.key.last(4)}"
        assert_not_includes(response.body, @api_key.key)
        assert_select ".prose", text: /Your API key is like your password/
      end

      should "not be visible to anonymous users" do
        get api_keys_path, as: :json
        assert_response 403
      end

      should "redirect the old listing URL" do
        get "/users/#{@user.id}/api_keys"

        assert_redirected_to api_keys_path
      end

      should "keep the search params when redirecting the old listing URL" do
        get "/users/#{@user.id}/api_keys", params: { search: { name: "blah" }}

        assert_redirected_to api_keys_path(search: { name: "blah" })
      end

      should "warn about API keys with IP ranges that are too broad" do
        api_key = build(:api_key, user: @user, permitted_ip_addresses: ["1.0.0.0/8"])
        api_key.save!(validate: false)
        get_auth api_keys_path, @user, reauthenticate: true

        assert_response :success
        assert_select "#api-key-#{api_key.id} .text-warning", text: /are deprecated/
        assert_select "#api-key-#{@api_key.id} .text-warning", count: 0
      end

      should "show moderator API keys without IPs as disabled" do
        moderator = create(:moderator_user)
        api_key = build(:api_key, user: moderator)
        api_key.save!(validate: false)
        get_auth api_keys_path, moderator, reauthenticate: true

        assert_response :success
        assert_select "#api-key-#{api_key.id} .text-danger", text: /Disabled/
      end

      should "not let a user see API keys belonging to other users" do
        get_auth api_keys_path, create(:superadmin_user), reauthenticate: true

        assert_response :success
        assert_select "#api-key-#{@api_key.id}", count: 0
      end

      should "not return the key in the API" do
        get_auth api_keys_path, @user, as: :json, reauthenticate: true

        assert_response :success
        assert_nil response.parsed_body.first["key"]
      end

      should "not allow searching by key" do
        get_auth api_keys_path(search: { key_like: "#{@api_key.key[0]}*" }), @user, as: :json, reauthenticate: true
        assert_response :success
        assert_equal(1, response.parsed_body.size)

        get_auth api_keys_path(search: { key_like: "does-not-match*" }), @user, as: :json, reauthenticate: true
        assert_response :success
        assert_equal(1, response.parsed_body.size)

        get_auth api_keys_path(search: { key: "does-not-match" }), @user, as: :json, reauthenticate: true
        assert_response :success
        assert_equal(1, response.parsed_body.size)
      end

      should "redirect to the confirm password page if the user hasn't recently authenticated" do
        login_as(@user)
        travel_to 2.hours.from_now do
          get api_keys_path
        end

        assert_redirected_to confirm_password_session_path(url: api_keys_path)
      end

      should "redirect to the confirm password page if the user reauthenticated more than 15 minutes ago" do
        login_as(@user, reauthenticate: true)
        travel_to 16.minutes.from_now do
          get api_keys_path
        end

        assert_redirected_to confirm_password_session_path(url: api_keys_path)
      end

      should "not redirect to the confirm password page if the user reauthenticated less than 15 minutes ago" do
        login_as(@user, reauthenticate: true)
        travel_to 14.minutes.from_now do
          get api_keys_path
        end

        assert_response :success
      end

      should "redirect to the confirm password page if the user has just logged in" do
        post session_path, params: { session: { name: @user.name, password: "password" }}
        get api_keys_path

        assert_redirected_to confirm_password_session_path(url: api_keys_path)
      end
    end

    context "#new action" do
      should "render for a Member user" do
        get_auth new_api_key_path, @user, reauthenticate: true

        assert_response :success
        assert_select "input[name='api_key[name]']"
        assert_select "input[type=checkbox][value='posts:index']"
      end

      should "pre-fill the form from the URL params" do
        get_auth new_api_key_path(api_key: { name: "MyApp", permissions: ["posts:index"] }), @user, reauthenticate: true

        assert_response :success
        assert_select "input[name='api_key[name]'][value='MyApp']"
        assert_select "input[type=checkbox][value='posts:index'][data-access=read][checked]"
        assert_select "input[type=checkbox][value='posts:create'][data-access=write]:not([checked])"
      end

      should "redirect the old new key URL and keep the params" do
        get "/users/#{@user.id}/api_keys/new", params: { api_key: { name: "MyApp" }}

        assert_redirected_to new_api_key_path(api_key: { name: "MyApp" })
      end

      should "fail for an Anonymous user" do
        get new_api_key_path
        assert_response 403
      end
    end

    context "#create action" do
      should "create a new API key and show the full key once" do
        post_auth api_keys_path, @user, params: { api_key: { name: "blah" }}, reauthenticate: true

        assert_response :success
        assert_equal("no-store", response.headers["Cache-Control"])
        assert_select "pre", text: @user.api_keys.last.key
        assert_equal("blah", @user.api_keys.last.name)
        assert_equal(true, @user.user_events.api_key_create.exists?(login_session_id: @user.login_sessions.last.login_id))
      end

      should "send a single email about the new key, without the key in it" do
        create(:email_address, user: @user)
        @user.update!(receive_email_notifications: true)

        perform_enqueued_jobs(only: MailDeliveryJob) do
          post_auth api_keys_path, @user, params: { api_key: { name: "blah" }}, reauthenticate: true
        end

        mail = ActionMailer::Base.deliveries.sole
        assert_match(/API key was created/, mail.subject)
        assert_not_includes(mail.body.to_s, @user.api_keys.last.key)
      end

      should "email the user even if they turned off email notifications" do
        create(:email_address, user: @user)
        @user.update!(receive_email_notifications: false)

        perform_enqueued_jobs(only: MailDeliveryJob) do
          post_auth api_keys_path, @user, params: { api_key: { name: "blah" }}, reauthenticate: true
        end

        assert_match(/API key was created/, ActionMailer::Base.deliveries.sole.subject)
      end

      should "show the form with the errors and no key when the key is invalid" do
        moderator = create(:moderator_user)
        post_auth api_keys_path, moderator, params: { api_key: { name: "blah", permitted_ip_addresses: "" }}, reauthenticate: true

        assert_response :success
        assert_select "#a-new"
        assert_select ".notice-error", text: /can't be blank/
        assert_select "pre", count: 0
        assert_equal(0, moderator.api_keys.count)
      end

      should "keep the IPs and permissions as typed when the key is invalid" do
        assert_no_difference("ApiKey.count") do
          post_auth api_keys_path, @user, params: { api_key: { name: "test", permitted_ip_addresses: "8.8.8.8 10.0.0.1", permissions: ["", "posts:index"] }}, reauthenticate: true
        end

        assert_response :success
        assert_select ".error", text: /can't include private IP address '10.0.0.1'/
        assert_select "input[name='api_key[permitted_ip_addresses]'][value='8.8.8.8 10.0.0.1']"
        assert_equal(["posts:index"], css_select("input[name='api_key[permissions][]'][checked]").pluck("value"))
      end

      should "not create a new API key through the API" do
        post_auth api_keys_path, @user, params: { api_key: { name: "blah" }}, as: :json, reauthenticate: true

        assert_response 406
        assert_equal(false, @user.api_keys.exists?(name: "blah"))
      end

      should "not create a new API key using the user's API key with another user's recently authenticated session" do
        login_as(create(:user), reauthenticate: true)
        post api_keys_path, as: :json, params: { api_key: { name: "blah" }}, headers: { HTTP_AUTHORIZATION: "Basic #{::Base64.strict_encode64("#{@user.name}:#{@api_key.key}")}" }

        assert_response 401
        assert_equal([@api_key], @user.api_keys.to_a)
      end
    end

    context "#edit action" do
      should "render for the API key owner" do
        get_auth edit_api_key_path(@api_key.id), @user, reauthenticate: true

        assert_response :success
        assert_select "form[action='#{api_key_path(@api_key)}'] input[name='api_key[name]']"
      end

      should "show the key's current IPs and permissions" do
        api_key = create(:api_key, user: @user, request: nil, permitted_ip_addresses: ["8.8.8.8", "9.9.9.0/24"], permissions: ["posts:index"])
        get_auth edit_api_key_path(api_key), @user, reauthenticate: true

        assert_response :success
        assert_select "input[name='api_key[permitted_ip_addresses]'][value='8.8.8.8 9.9.9.0/24']"
        assert_equal(["posts:index"], css_select("input[name='api_key[permissions][]'][checked]").pluck("value"))
      end

      should "fail for someone else" do
        get_auth edit_api_key_path(@api_key.id), create(:user), reauthenticate: true
        assert_response 403
      end
    end

    context "#update action" do
      should "render for the API key owner" do
        put_auth api_key_path(@api_key.id), @user, params: { api_key: { name: "blah", permitted_ip_addresses: "1.2.3.4" }}, reauthenticate: true

        assert_redirected_to api_keys_path
        assert_equal("blah", @api_key.reload.name)
        assert_equal(["1.2.3.4"], @api_key.permitted_ip_addresses.map(&:to_s))
        assert_equal(true, @user.user_events.api_key_update.exists?(login_session_id: @user.login_sessions.last.login_id))
      end

      should "keep the key's IPs and permissions when only the name is changed" do
        api_key = create(:api_key, user: @user, request: nil, name: "old", permitted_ip_addresses: ["8.8.8.8", "9.9.9.0/24"], permissions: ["posts:index"])
        put_auth api_key_path(api_key), @user, params: { api_key: { name: "new" }}, reauthenticate: true

        assert_redirected_to api_keys_path
        assert_equal("new", api_key.reload.name)
        assert_equal(["8.8.8.8", "9.9.9.0/24"], api_key.permitted_ip_addresses.map(&:to_s))
        assert_equal(["posts:index"], api_key.permissions)
      end

      should "fail for someone else" do
        put_auth api_key_path(@api_key.id), create(:user), reauthenticate: true
        assert_response 403
      end
    end

    context "#destroy" do
      should "delete the user's API key" do
        delete_auth api_key_path(@api_key.id), @user, reauthenticate: true

        assert_redirected_to api_keys_path
        assert_raise(ActiveRecord::RecordNotFound) { @api_key.reload }
        assert_equal(true, @user.user_events.api_key_delete.exists?(login_session_id: @user.login_sessions.last.login_id))
      end

      should "not allow deleting another user's API key" do
        delete_auth api_key_path(@api_key.id), create(:user), reauthenticate: true

        assert_response 403
        assert_not_nil(@api_key.reload)
      end
    end
  end
end
