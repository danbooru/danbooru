require "test_helper"

class LoginVerificationsControllerTest < ActionDispatch::IntegrationTest
  context "The login verifications controller" do
    setup do
      @user = create(:user, :with_email)
      @login_event = create(:user_event, user: @user, category: :login_pending_verification, ip_addr: "1.2.3.4", created_at: 1.minute.ago)
      @signed_login_event = @login_event.generate_token_for(:login_verification)
      @expired_login_event = travel_to(1.hour.ago) { @login_event.generate_token_for(:login_verification) }
    end

    context "new action" do
      should "show the login to verify without verifying it" do
        assert_no_difference(-> { @user.user_events.login_verification.count }) do
          get new_login_verification_path, params: { signed_login_event: @signed_login_event }
        end

        assert_response :success
        assert_select "form[action='#{login_verification_path}']"
        assert_select "input[name='signed_login_event'][value='#{@signed_login_event}']"
        assert_match("1.2.3.4", response.body)
        assert_select "a[href='#{password_reset_path}']", text: "Change your password"
      end

      should "show the login to verify if the user is logged in on another device" do
        get_auth new_login_verification_path, @user, params: { signed_login_event: @signed_login_event }

        assert_response :success
        assert_select "a[href='#{edit_password_path}']", text: "Change your password"
        assert_select "form[action='#{login_verification_path}']"
      end

      should "show the login to verify if the user is logged in on another device and has to enable 2FA" do
        Danbooru.config.stubs(:require_2fa_for_approvers?).returns(true)
        login_as(@user)
        @user.update!(level: User::Levels::APPROVER)

        get new_login_verification_path, params: { signed_login_event: @signed_login_event }
        assert_response :success

        post login_verification_path, params: { signed_login_event: @signed_login_event }
        assert_equal(true, @user.user_events.login_location_verified.exists?)
      end

      should "show that the login was verified instead of the form after it's verified" do
        post login_verification_path, params: { signed_login_event: @signed_login_event }
        get new_login_verification_path, params: { signed_login_event: @signed_login_event }

        assert_response :success
        assert_select "form[action='#{login_verification_path}']", count: 0
        assert_match("Login verified", response.body)
      end

      should "show an error for an expired link" do
        get new_login_verification_path, params: { signed_login_event: @expired_login_event }

        assert_response 404
        assert_select "form[action='#{login_verification_path}']", count: 0
        assert_match("This link has expired", response.body)
      end

      should "show an error for an invalid link" do
        get new_login_verification_path, params: { signed_login_event: @signed_login_event.chop }

        assert_response 404
        assert_select "form[action='#{login_verification_path}']", count: 0
        assert_match("This link has expired", response.body)
      end

      should "return 400 for a signed_login_event param that is missing, an array, or a hash" do
        get new_login_verification_path
        assert_response 400

        get new_login_verification_path, params: { signed_login_event: ["x"] }
        assert_response 400

        get new_login_verification_path, params: { signed_login_event: { a: "x" }}
        assert_response 400
      end

      should "not respond to .json requests" do
        get "/login_verification/new.json", params: { signed_login_event: @signed_login_event }
        assert_response 404
      end

      should "show the login to verify if a different user is logged in" do
        get_auth new_login_verification_path, create(:user), params: { signed_login_event: @signed_login_event }

        assert_response :success
        assert_select "form[action='#{login_verification_path}']"
      end

      should "respond to HEAD requests" do
        head new_login_verification_path(signed_login_event: @signed_login_event)
        assert_response :success
      end
    end

    context "create action" do
      should "authorize the login's location and record who verified it" do
        assert_difference(-> { @user.user_events.login_verification.count }, 1) do
          post login_verification_path, params: { signed_login_event: @signed_login_event }, headers: { REMOTE_ADDR: "5.6.7.8" }
        end

        assert_redirected_to new_login_verification_path(signed_login_event: @signed_login_event)
        assert_equal(true, @user.user_events.login_verification.exists?(ip_addr: "5.6.7.8", login_session_id: nil))
        assert_equal(true, @user.user_events.login_location_verified.exists?(ip_addr: "1.2.3.4", login_session_id: nil))
      end

      should "authorize the login's location if the user is logged in on another device" do
        assert_difference(-> { @user.user_events.login_location_verified.count }, 1) do
          post_auth login_verification_path, @user, params: { signed_login_event: @signed_login_event }
        end

        assert_redirected_to new_login_verification_path(signed_login_event: @signed_login_event)
      end

      should "not record a login twice if the link is used again" do
        post login_verification_path, params: { signed_login_event: @signed_login_event }

        assert_no_difference(-> { @user.user_events.login_verification.count + @user.user_events.login_location_verified.count }) do
          post login_verification_path, params: { signed_login_event: @signed_login_event }
        end

        assert_redirected_to new_login_verification_path(signed_login_event: @signed_login_event)
      end

      should "not record the login session of a different user who verifies the link" do
        post_auth login_verification_path, create(:user), params: { signed_login_event: @signed_login_event }

        assert_equal(true, @user.user_events.login_verification.exists?(login_session_id: nil))
      end

      should "not authorize an expired link" do
        assert_no_difference(-> { @user.user_events.login_verification.count }) do
          post login_verification_path, params: { signed_login_event: @expired_login_event }
        end

        assert_response 404
        assert_match("This link has expired", response.body)
      end

      should "not authorize an invalid link" do
        assert_no_difference(-> { @user.user_events.login_verification.count }) do
          post login_verification_path, params: { signed_login_event: @signed_login_event.chop }
        end

        assert_response 404
      end

      should "not authorize a login after the user changed their password" do
        @user.update!(password: "new password")

        assert_no_difference(-> { @user.user_events.login_location_verified.count }) do
          post login_verification_path, params: { signed_login_event: @signed_login_event }
        end

        assert_response 404
      end

      should "not authorize a login after the user changed their email address" do
        @user.email_address.update!(address: "new@example.com")

        assert_no_difference(-> { @user.user_events.login_location_verified.count }) do
          post login_verification_path, params: { signed_login_event: @signed_login_event }
        end

        assert_response 404
      end

      should "let the login's location log in when it's verified from another device" do
        user = create(:builder_user, password: "password", email_address_attributes: { address: "user@example.com" })
        perform_enqueued_jobs do
          post session_path, params: { session: { name: user.name, password: "password" }}, headers: { REMOTE_ADDR: "1.2.3.4" }
        end
        assert_response 401

        reset!
        get CGI.unescapeHTML(ActionMailer::Base.deliveries.last.body.to_s[%r{http://[^"]*/login_verification/new\?[^"]*}])
        assert_response :success
        signed_login_event = css_select("input[name='signed_login_event']").first["value"]
        post login_verification_path, params: { signed_login_event: signed_login_event }, headers: { REMOTE_ADDR: "5.6.7.8" }

        reset!
        post session_path, params: { session: { name: user.name, password: "password" }}, headers: { REMOTE_ADDR: "1.2.3.4" }
        assert_redirected_to root_path
        assert_equal(user.id, session[:user_id])
      end

      should "not let the location the login was verified from log in without verification" do
        user = create(:builder_user, password: "password", email_address_attributes: { address: "user@example.com" })
        post session_path, params: { session: { name: user.name, password: "password" }}, headers: { REMOTE_ADDR: "1.2.3.4" }
        signed_login_event = user.user_events.login_pending_verification.last.generate_token_for(:login_verification)
        post login_verification_path, params: { signed_login_event: signed_login_event }, headers: { REMOTE_ADDR: "5.6.7.8" }

        reset!
        post session_path, params: { session: { name: user.name, password: "password" }}, headers: { REMOTE_ADDR: "5.6.7.8" }
        assert_response 401
        assert_nil(session[:user_id])
      end

      should "rate limit verifying logins" do
        Danbooru.config.stubs(:rate_limits_enabled?).returns(true)
        create(:rate_limit, action: "login_verifications:create", key: @user.cache_key, limited: true)

        post_auth login_verification_path, @user, params: { signed_login_event: @signed_login_event.chop }

        assert_response 429
      end

      should "return 400 for a signed_login_event param that is an array or a hash" do
        post login_verification_path, params: { signed_login_event: ["x"] }
        assert_response 400

        post login_verification_path, params: { signed_login_event: { a: "x" }}
        assert_response 400
      end

      should "let a banned user verify their login" do
        user = create(:banned_user)
        login_event = create(:user_event, user: user, category: :login_pending_verification)

        assert_difference(-> { user.user_events.login_verification.count }, 1) do
          post_auth login_verification_path, user, params: { signed_login_event: login_event.generate_token_for(:login_verification) }
        end
      end

      should "not verify a login from a .json request" do
        assert_no_difference(-> { @user.user_events.login_verification.count }) do
          post "/login_verification.json", params: { signed_login_event: @signed_login_event }
        end

        assert_response 404
      end
    end
  end
end
