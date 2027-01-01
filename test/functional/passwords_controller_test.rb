require "test_helper"

class PasswordsControllerTest < ActionDispatch::IntegrationTest
  context "The passwords controller" do
    setup do
      @user = create(:user, password: "12345678")
    end

    context "edit action" do
      should "work for a user viewing their own change password page" do
        get_auth edit_user_password_path(@user), @user
        assert_response :success
        assert_equal("no-store", response.headers["Cache-Control"])
      end

      should "not work for a user viewing another users's change password page" do
        get_auth edit_user_password_path(@user), create(:superadmin_user)
        assert_response 403
      end

      should "redirect to the login page for a logged out user" do
        get edit_password_path
        assert_redirected_to login_path(url: edit_password_path)
      end

      should "return an error for an invalid user_id param" do
        get_auth edit_password_path(user_id: [@user.id]), @user
        assert_response 400
      end
    end

    context "/.well-known/change-password" do
      should "redirect to the /password/edit page" do
        get "/.well-known/change-password"
        assert_redirected_to edit_password_path
      end
    end

    context "update action" do
      should "stop asking the user to change a password that was in a data breach after they change it" do
        @user.update!(password: "password")
        login_as(@user)
        Danbooru.config.stubs(:pwned_passwords_enabled?).returns(true)

        post reauthenticate_session_path, params: { session: { password: "password" }}
        get user_path(@user)
        assert_select ".insecure-password-notice"

        get edit_password_path
        assert_select ".insecure-password-notice", count: 0

        # The hash starts with the same 5 characters as the hash of "password", so they share a saved response.
        new_password = "unbreached password 373317"
        put user_password_path(@user), params: { user: { current_password: "password", password: new_password, password_confirmation: new_password }}
        assert_redirected_to @user

        get user_path(@user)
        assert_select ".insecure-password-notice", count: 0
      end

      should "not change the password to a password that was in a data breach" do
        login_as(@user)
        Danbooru.config.stubs(:pwned_passwords_enabled?).returns(true)

        put user_password_path(@user), params: { user: { current_password: "12345678", password: "password", password_confirmation: "password" }}

        assert_response :success
        assert_match(/Password has appeared in a data breach/, response.body)
        assert_equal(true, @user.reload.authenticate_password("12345678"))
      end

      should "update the password when given a valid old password" do
        put_auth user_password_path(@user), @user, params: { user: { current_password: "12345678", password: "abcdefgh", password_confirmation: "abcdefgh" }}

        assert_redirected_to @user
        assert_equal(false, @user.reload.authenticate_password("12345678"))
        assert_equal(true, @user.authenticate_password("abcdefgh"))
        assert_equal(true, @user.user_events.password_change.exists?(login_session_id: @user.login_sessions.last.login_id))
      end

      should "email the user when their password is changed" do
        create(:email_address, user: @user, address: "bob@ogres.net")
        perform_enqueued_jobs(only: MailDeliveryJob) do
          put_auth user_password_path(@user), @user, params: { user: { current_password: "12345678", password: "abcdefgh", password_confirmation: "abcdefgh" }}
        end

        assert_redirected_to @user
        assert_equal([["bob@ogres.net"]], ActionMailer::Base.deliveries.map(&:to))
        assert_match(/password was changed/, ActionMailer::Base.deliveries.last.subject)
      end

      should "limit password changes to 10, then 1 per 5 minutes" do
        login_as(@user)
        Danbooru.config.stubs(:rate_limits_enabled?).returns(true)
        freeze_time

        10.times do
          put user_password_path(@user), params: { user: { current_password: "wrong", password: "abcdefgh", password_confirmation: "abcdefgh" }}
          assert_response :success
        end

        put user_password_path(@user), params: { user: { current_password: "wrong", password: "abcdefgh", password_confirmation: "abcdefgh" }}
        assert_response 429

        travel 4.minutes
        put user_password_path(@user), params: { user: { current_password: "wrong", password: "abcdefgh", password_confirmation: "abcdefgh" }}
        assert_response 429

        travel 9.minutes
        put user_password_path(@user), params: { user: { current_password: "wrong", password: "abcdefgh", password_confirmation: "abcdefgh" }}
        assert_response :success
      end

      should "limit the number of password change emails sent to an account" do
        create(:email_address, user: @user, is_verified: false)
        login_as(@user)
        Danbooru.config.stubs(:rate_limits_enabled?).returns(true)

        5.times do
          put user_password_path(@user), params: { user: { current_password: "12345678", password: "12345678", password_confirmation: "12345678" }}
          assert_redirected_to @user
        end

        assert_enqueued_emails 3
      end

      should "not email the user when the password isn't changed" do
        create(:email_address, user: @user)
        put_auth user_password_path(@user), @user, params: { user: { current_password: "12345678", password: "abcdefgh", password_confirmation: "wrong" }}

        assert_response :success
        assert_no_enqueued_emails
      end

      should "revoke the user's other login sessions" do
        login_as(@user)
        @other_session = create(:login_session, user: @user)
        put user_password_path(@user), params: { user: { current_password: "12345678", password: "abcdefgh", password_confirmation: "abcdefgh" }}

        assert_redirected_to @user
        assert_equal(true, @other_session.reload.revoked?)
        assert_equal(true, @user.login_sessions.find_by!(login_id: session[:login_id]).active?)
      end

      should "not work for a logged out user" do
        put password_path, params: { user: { current_password: "12345678", password: "abcdefgh", password_confirmation: "abcdefgh" }}

        assert_response 403
      end

      should "return an error for invalid user params" do
        put_auth user_password_path(@user), @user, params: { user: "foo" }

        assert_response 400
      end

      should "not allow users to change the password of other users" do
        @superadmin = create(:superadmin_user)
        put_auth user_password_path(@user), @superadmin, params: { user: { current_password: "12345678", password: "abcdefgh", password_confirmation: "abcdefgh" }}

        assert_response 403
        assert_equal(true, @user.reload.authenticate_password("12345678"))
        assert_equal(false, @user.authenticate_password("abcdefgh"))
        assert_equal(false, @user.user_events.password_change.exists?)
      end

      should "not update the password when given an invalid old password" do
        put_auth user_password_path(@user), @user, params: { user: { current_password: "3qoirjqe", password: "abcdefgh", password_confirmation: "abcdefgh" }}

        assert_response :success
        assert_equal(true, @user.reload.authenticate_password("12345678"))
        assert_equal(false, @user.authenticate_password("abcdefgh"))
        assert_equal(false, @user.user_events.password_change.exists?)
        assert_equal(true, @user.user_events.failed_reauthenticate.exists?(login_session_id: @user.login_sessions.last.login_id))
      end

      should "not ask you to change your username when the current password is wrong" do
        user = create(:user)
        put_auth user_password_path(user), user, params: { user: { current_password: "wrong", password: "abcdefgh", password_confirmation: "abcdefgh" }}

        assert_response :success
        assert_select ".user_current_password", text: /is incorrect/
        assert_select "#invalid-name-notice", count: 0
      end

      should "not update the password when password confirmation fails for the new password" do
        put_auth user_password_path(@user), @user, params: { user: { current_password: "12345678", password: "abcdefgh", password_confirmation: "qerogijqe" }}

        assert_response :success
        assert_equal(true, @user.reload.authenticate_password("12345678"))
        assert_equal(false, @user.authenticate_password("abcdefgh"))
        assert_equal(false, @user.user_events.password_change.exists?)
      end

      should "not update the password when the new password is blank" do
        put_auth user_password_path(@user), @user, params: { user: { current_password: "12345678", password: "", password_confirmation: "" }}

        assert_response :success
        assert_equal(true, @user.reload.authenticate_password("12345678"))
        assert_equal(false, @user.user_events.password_change.exists?)
      end

      should "not update the password when the new password is missing" do
        put_auth user_password_path(@user), @user, params: { user: { current_password: "12345678" }}

        assert_response :success
        assert_equal(true, @user.reload.authenticate_password("12345678"))
        assert_equal(false, @user.user_events.password_change.exists?)
      end

      should "not update the password when the new password is an array" do
        put_auth user_password_path(@user), @user, params: { user: { current_password: "12345678", password: ["a"] * 8, password_confirmation: ["a"] * 8 }}

        assert_response :success
        assert_equal(true, @user.reload.authenticate_password("12345678"))
        assert_equal(false, @user.user_events.password_change.exists?)
      end

      should "not update the password when the password confirmation is missing" do
        put_auth user_password_path(@user), @user, params: { user: { current_password: "12345678", password: "abcdefgh" }}

        assert_response :success
        assert_equal(true, @user.reload.authenticate_password("12345678"))
        assert_equal(false, @user.user_events.password_change.exists?)
      end

      context "for a user with 2FA enabled" do
        setup do
          @user = create(:user_with_2fa, password: "12345678")
        end

        should "change the user's password when the verification code is correct" do
          put_auth user_password_path(@user), @user, params: { user: { current_password: "12345678", password: "abcdefgh", password_confirmation: "abcdefgh", verification_code: @user.totp.code }}

          assert_redirected_to @user
          assert_equal(true, @user.reload.authenticate_password("abcdefgh"))
          assert_equal(true, @user.user_events.password_change.exists?(login_session_id: @user.login_sessions.last.login_id))
        end

        should "change the user's password when the current password and verification code are numbers in JSON" do
          user = create(:user_with_2fa, password: "987654321")
          login_as(user)
          # 2FA codes can start with a zero, which a JSON number can't.
          travel_to(30.seconds.from_now) while user.totp.code.start_with?("0")
          put user_password_path(user, format: :html), params: { user: { current_password: 987_654_321, password: "abcdefgh", password_confirmation: "abcdefgh", verification_code: user.totp.code.to_i }}, as: :json

          assert_equal(true, user.reload.authenticate_password("abcdefgh").present?)
        end

        should "not change the user's password when the verification code has already been used" do
          freeze_time
          code = @user.totp.code

          put_auth user_password_path(@user), @user, params: { user: { current_password: "12345678", password: "abcdefgh", password_confirmation: "abcdefgh", verification_code: code }}
          assert_redirected_to @user

          put_auth user_password_path(@user), @user, params: { user: { current_password: "abcdefgh", password: "hgfedcba", password_confirmation: "hgfedcba", verification_code: code }}

          assert_response :success
          assert_match(/has already been used/, response.body)
          assert_equal(true, @user.reload.authenticate_password("abcdefgh"))
          assert_equal(true, @user.user_events.totp_failed_reauthenticate.exists?)
        end

        should "not use up the verification code when the new password is invalid" do
          freeze_time
          code = @user.totp.code

          put_auth user_password_path(@user), @user, params: { user: { current_password: "12345678", password: "abcdefgh", password_confirmation: "wrong", verification_code: code }}
          assert_response :success

          put_auth user_password_path(@user), @user, params: { user: { current_password: "12345678", password: "abcdefgh", password_confirmation: "abcdefgh", verification_code: code }}

          assert_redirected_to @user
          assert_equal(true, @user.reload.authenticate_password("abcdefgh"))
        end

        should "not change the user's password when given a backup code" do
          backup_code = @user.backup_codes.first
          put_auth user_password_path(@user), @user, params: { user: { current_password: "12345678", password: "abcdefgh", password_confirmation: "abcdefgh", verification_code: backup_code }}

          assert_response :success
          assert_equal(true, @user.reload.authenticate_password("12345678"))
          assert_equal(false, @user.user_events.password_change.exists?)
          assert_equal(true, @user.backup_codes.include?(backup_code))
          assert_equal(true, @user.user_events.totp_failed_reauthenticate.exists?(login_session_id: @user.login_sessions.last.login_id))
        end

        should "not change the user's password when the verification code is incorrect" do
          put_auth user_password_path(@user), @user, params: { user: { current_password: "12345678", password: "abcdefgh", password_confirmation: "abcdefgh", verification_code: "wrong" }}

          assert_response :success
          assert_equal(true, @user.reload.authenticate_password("12345678"))
          assert_equal(false, @user.user_events.password_change.exists?)
          assert_equal(true, @user.user_events.totp_failed_reauthenticate.exists?(login_session_id: @user.login_sessions.last.login_id))
        end

        should "not change the user's password if the account has made too many 2FA attempts" do
          login_as(@user)
          User.any_instance.stubs(:limit_2fa_attempts!).raises(RateLimiter::RateLimitError)
          put user_password_path(@user), params: { user: { current_password: "12345678", password: "abcdefgh", password_confirmation: "abcdefgh", verification_code: @user.totp.code }}

          assert_response 429
          assert_equal(true, @user.reload.authenticate_password("12345678"))
          assert_equal(false, @user.user_events.password_change.exists?)
        end

        should "only count a wrong code as a 2FA attempt if the current password was right" do
          login_as(@user)
          Danbooru.config.stubs(:rate_limits_enabled?).returns(true)

          put user_password_path(@user), params: { user: { current_password: "wrong", password: "abcdefgh", password_confirmation: "abcdefgh", verification_code: "wrong" }}
          assert_response :success
          assert_equal(false, RateLimit.exists?(action: "users:verify_2fa", key: @user.cache_key))

          put user_password_path(@user), params: { user: { current_password: "12345678", password: "abcdefgh", password_confirmation: "abcdefgh", verification_code: "wrong" }}
          assert_response :success
          assert_equal(true, RateLimit.exists?(action: "users:verify_2fa", key: @user.cache_key))
        end
      end
    end
  end
end
