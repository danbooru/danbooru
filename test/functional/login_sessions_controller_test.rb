require "test_helper"

class LoginSessionsControllerTest < ActionDispatch::IntegrationTest
  context "The login sessions controller" do
    setup do
      @user = create(:user)
      @other_session = create(:login_session, user: @user)
      @logged_out_session = create(:login_session, user: @user, status: :logged_out)
      create(:login_session) # someone else's session
    end

    context "index action" do
      should "list the user's active sessions" do
        get_auth login_sessions_path, @user
        current_session = @user.login_sessions.find_by!(login_id: session[:login_id])

        assert_response :success
        assert_select ".login-session", count: 2
        assert_select "[data-id='#{@other_session.id}'] a", text: "Log out", count: 1
        assert_select "[data-id='#{current_session.id}']", text: /This session/
        assert_select "[data-id='#{current_session.id}'] a", text: "Log out", count: 0
      end

      should "show where the session logged in from" do
        user_agent = "Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:146.0) Gecko/20100101 Firefox/146.0"
        create(:user_event, user: @user, login_session: @other_session, category: :totp_login, ip_addr: "1.2.3.4", user_agent: user_agent)
        create(:user_event, user: @user, login_session: @other_session, category: :reauthenticate, ip_addr: "5.6.7.8")

        get_auth login_sessions_path, @user

        assert_response :success
        assert_select "[data-id='#{@other_session.id}']", text: /Firefox 146 on Windows/
        assert_select "[data-id='#{@other_session.id}']", text: /1\.2\.3\.4/
        assert_select "[data-id='#{@other_session.id}']", text: /5\.6\.7\.8/, count: 0
      end

      should "show the location the session logged in from" do
        create(:ip_geolocation, ip_addr: "1.2.3.4", city: "Chicago", country: "US")
        create(:user_event, user: @user, login_session: @other_session, category: :login, ip_addr: "1.2.3.4")

        get_auth login_sessions_path, @user

        assert_response :success
        assert_select "[data-id='#{@other_session.id}']", text: /1\.2\.3\.4\s+\(Chicago, US\)/
      end

      should "show where a session that was started by signing up came from" do
        user_agent = "Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:146.0) Gecko/20100101 Firefox/146.0"
        post users_path, params: { user: { name: "new_user", password: "xxxxxxx1", password_confirmation: "xxxxxxx1" }}, headers: { REMOTE_ADDR: "1.2.3.4", HTTP_USER_AGENT: user_agent }
        get login_sessions_path

        assert_response :success
        assert_select ".login-session", count: 1, text: /Firefox 146 on Windows.*from 1\.2\.3\.4/m
      end

      should "show where a session that was started by resetting a password came from" do
        user = create(:user)
        user_agent = "Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:146.0) Gecko/20100101 Firefox/146.0"
        put password_reset_path, params: { user: { signed_id: user.generate_token_for(:password_reset), password: "xxxxxxx1", password_confirmation: "xxxxxxx1" }}, headers: { REMOTE_ADDR: "1.2.3.4", HTTP_USER_AGENT: user_agent }
        get login_sessions_path

        assert_response :success
        assert_select ".login-session", count: 1, text: /Firefox 146 on Windows.*from 1\.2\.3\.4/m
      end

      should "show sessions without a login event as an unknown device" do
        get_auth login_sessions_path, @user

        assert_response :success
        assert_select "[data-id='#{@other_session.id}']", text: /Unknown device/
      end

      should "search the user's active sessions" do
        get_auth login_sessions_path(format: :json, search: { id: @other_session.id }), @user
        assert_response :success
        assert_equal([@other_session.id], response.parsed_body.pluck("id"))

        get login_sessions_path(format: :json, search: { status: "logged_out" })
        assert_response :success
        assert_equal([], response.parsed_body)
      end

      should "list the most recently used sessions first" do
        @other_session.update!(last_seen_at: 2.days.ago)
        older_session = create(:login_session, user: @user, last_seen_at: 3.days.ago)
        newer_session = create(:login_session, user: @user, last_seen_at: @other_session.last_seen_at)

        get_auth login_sessions_path(format: :json), @user

        assert_response :success
        assert_equal([newer_session.id, @other_session.id, older_session.id], response.parsed_body.pluck("id").last(3))
      end

      should "only list the user's own sessions for staff" do
        [create(:moderator_user), create(:admin_user), create(:superadmin_user)].each do |user|
          get_auth login_sessions_path(format: :json), user

          assert_response :success
          assert_equal([user.id], response.parsed_body.pluck("user_id"))
        end
      end

      should "not include the login ID or session ID in the API" do
        get_auth login_sessions_path(format: :json), @user
        assert_response :success
        assert_equal(%w[created_at id last_seen_at status updated_at user_id], response.parsed_body.first.keys.sort)

        get login_sessions_path(format: :json, only: "id,login_id,session_id")
        assert_response :success
        assert_equal(%w[id], response.parsed_body.first.keys)

        get login_sessions_path(format: :xml)
        assert_response :success
        assert_no_match(/login-id|session-id/, response.body)
      end

      should "work with an API key" do
        api_key = create(:api_key, user: @user)
        credentials = ActionController::HttpAuthentication::Basic.encode_credentials(@user.name, api_key.key)
        get login_sessions_path(format: :json), headers: { Authorization: credentials }

        assert_response :success
        assert_equal([@other_session.id], response.parsed_body.pluck("id"))
      end

      should "not work for anonymous users" do
        get login_sessions_path

        assert_response 403
      end

      should "show sessions that don't have a last seen time" do
        user = create(:user)
        login_session = create(:login_session, user: user, last_seen_at: nil)

        get_auth login_sessions_path, user

        assert_response :success
        assert_select "[data-id='#{login_session.id}']", text: /Last seen unknown/
      end
    end

    context "show action" do
      should "redirect to the index page" do
        get_auth login_session_path(@other_session), @user

        assert_redirected_to login_sessions_path(search: { id: @other_session.id })
      end

      should "work with the JSON API" do
        get_auth login_session_path(@other_session, format: :json), @user

        assert_response :success
        assert_equal(@other_session.id, response.parsed_body["id"])
        assert_equal(%w[created_at id last_seen_at status updated_at user_id], response.parsed_body.keys.sort)
      end

      should "not show another user's session to users of any level" do
        [create(:user), create(:moderator_user), create(:admin_user), create(:superadmin_user)].each do |user|
          get_auth login_session_path(@other_session, format: :json), user

          assert_response 404
        end
      end

      should "not work for anonymous users" do
        get login_session_path(@other_session)

        assert_response 404
      end
    end

    context "destroy action" do
      should "log out another one of the user's sessions" do
        login_as(@user)
        other_browser = open_session
        other_browser.post session_path, params: { session: { name: @user.name, password: @user.password }}
        other_browser.get profile_path(format: :json)
        assert_equal(@user.id, other_browser.response.parsed_body["id"])
        other_session = @user.login_sessions.find_by!(login_id: other_browser.session[:login_id])

        delete_auth login_session_path(other_session), @user

        assert_redirected_to login_sessions_path
        assert_equal("revoked", other_session.reload.status)
        assert_equal("active", @user.login_sessions.find_by!(login_id: session[:login_id]).status)
        assert_equal(1, @user.user_events.login_session_revoke.count)

        other_browser.get profile_path(format: :json)
        assert_nil(other_browser.response.parsed_body["id"])

        get login_sessions_path
        assert_response :success
      end

      should "work with the JSON API" do
        delete_auth login_session_path(@other_session, format: :json), @user

        assert_response 204
        assert_equal("revoked", @other_session.reload.status)
      end

      should "work for banned users" do
        user = create(:banned_user)
        other_session = create(:login_session, user: user)

        delete_auth login_session_path(other_session), user

        assert_redirected_to login_sessions_path
        assert_equal("revoked", other_session.reload.status)
      end

      should "work for restricted users" do
        user = create(:restricted_user)
        other_session = create(:login_session, user: user)

        delete_auth login_session_path(other_session), user

        assert_redirected_to login_sessions_path
        assert_equal("revoked", other_session.reload.status)
      end

      should "not log out the current session" do
        login_as(@user)
        current_session = @user.login_sessions.find_by!(login_id: session[:login_id])

        delete login_session_path(current_session)

        assert_response 404
        assert_equal("active", current_session.reload.status)
      end

      should "not trust the IP address it was done from for later logins" do
        login_as(@user)
        delete login_session_path(@other_session), headers: { REMOTE_ADDR: "1.2.3.4" }

        assert_equal("revoked", @other_session.reload.status)
        assert_equal("1.2.3.4", @user.user_events.login_session_revoke.last.ip_addr.to_s)
        assert_equal(false, @user.authorized_ip?(Danbooru::IpAddress.new("1.2.3.4")))
      end

      should "not let users of any level log out another user's session" do
        [create(:user), create(:moderator_user), create(:admin_user), create(:superadmin_user)].each do |user|
          delete_auth login_session_path(@other_session), user

          assert_response 404
          assert_equal("active", @other_session.reload.status)
        end
      end

      should "not work for sessions that have already ended" do
        delete_auth login_session_path(@logged_out_session), @user

        assert_response 404
        assert_equal("logged_out", @logged_out_session.reload.status)
        assert_equal(false, @user.user_events.login_session_revoke.exists?)
      end

      should "not work with an API key" do
        api_key = create(:api_key, user: @user)
        credentials = ActionController::HttpAuthentication::Basic.encode_credentials(@user.name, api_key.key)
        delete login_session_path(@other_session, format: :json), headers: { Authorization: credentials }

        assert_response 403
        assert_equal("active", @other_session.reload.status)
      end

      should "not work for anonymous users" do
        delete login_session_path(@other_session)

        assert_response 404
        assert_equal("active", @other_session.reload.status)
      end
    end
  end
end
