require "test_helper"

class PasswordResetsControllerTest < ActionDispatch::IntegrationTest
  context "The passwords resets controller" do
    context "show action" do
      should "work for a logged-out user" do
        get password_reset_path
        assert_response :success
        assert_equal("no-store", response.headers["Cache-Control"])
      end

      should "redirect to the profile page for a logged-in user" do
        get_auth password_reset_path, create(:user)

        assert_redirected_to profile_path
        assert_equal("Already logged in", flash[:notice])
      end
    end

    context "create action" do
      should "redirect to the profile page for a logged-in user" do
        post_auth password_reset_path, create(:user), params: { user: { name: "foobar@gmail.com" }}

        assert_redirected_to profile_path
        assert_equal("Already logged in", flash[:notice])
      end

      should "limit the number of password reset emails sent to an account across all IPs" do
        @user = create(:user, email_address: build(:email_address))
        Danbooru.config.stubs(:rate_limits_enabled?).returns(true)

        3.times do |n|
          post password_reset_path, params: { user: { name: @user.name }}, headers: { REMOTE_ADDR: "10.0.#{n}.1" }
          assert_redirected_to password_reset_path
        end
        assert_enqueued_emails 3

        travel(11.minutes)
        post password_reset_path, params: { user: { name: @user.name }}, headers: { REMOTE_ADDR: "10.0.3.1" }
        assert_enqueued_emails 4

        post password_reset_path, params: { user: { name: @user.name }}, headers: { REMOTE_ADDR: "10.0.4.1" }
        assert_redirected_to password_reset_path
        assert_enqueued_emails 4
        assert_equal(5, @user.user_events.password_reset_request.count)
      end

      should "include the request ID in the email, but not the request URL" do
        @user = create(:user, email_address: build(:email_address))

        perform_enqueued_jobs do
          post password_reset_path(foo: "hunter2"), params: { user: { name: @user.name }}
        end

        mail = ActionMailer::Base.deliveries.last
        assert_equal(response.headers["X-Request-Id"], mail.header["X-Request-Id"].value)
        assert_not_includes(mail.to_s, "hunter2")
      end

      should "not send a password reset email to the system user" do
        @user = create(:user, email_address: build(:email_address))
        Danbooru.config.stubs(:system_user).returns(@user.name)
        post password_reset_path, params: { user: { name: @user.name }}

        assert_redirected_to password_reset_path
        assert_no_enqueued_emails
      end

      should "look up the IP even when the account does not exist" do
        Danbooru.config.stubs(:ip_intelligence_provider).returns("ipregistry://ipregistry-key")
        stub_request(:get, "https://api.ipregistry.co/45.83.91.1").to_return_json(body: { connection: { type: "isp" }, security: { is_vpn: false }})

        post password_reset_path, params: { user: { name: "foobar@gmail.com" }}, headers: { REMOTE_ADDR: "45.83.91.1" }

        assert_redirected_to password_reset_path
        assert_equal(true, IpGeolocation.exists?(ip_addr: "45.83.91.1"))
      end

      context "for an account identified by an email address" do
        should "send a password reset email if the account exists and has a verified email address" do
          @user = create(:user, email_address: create(:email_address, address: "Foo.Bar+nospam@Googlemail.com", is_verified: true))
          post password_reset_path, params: { user: { name: "foobar@gmail.com" }}

          assert_redirected_to password_reset_path
          assert_equal(true, @user.user_events.password_reset_request.exists?(login_session_id: nil))
          assert_enqueued_email_with UserMailer.with_request(request), :password_reset, args: [@user], queue: "default"
          perform_enqueued_jobs
          assert_performed_jobs(1, only: MailDeliveryJob)
        end

        should "send a password reset email if the account exists and has an unverified email address" do
          @user = create(:user, email_address: create(:email_address, address: "Foo.Bar+nospam@Googlemail.com", is_verified: false))
          post password_reset_path, params: { user: { name: "foobar@gmail.com" }}

          assert_redirected_to password_reset_path
          assert_equal(true, @user.user_events.password_reset_request.exists?(login_session_id: nil))
          assert_enqueued_email_with UserMailer.with_request(request), :password_reset, args: [@user], queue: "default"
          perform_enqueued_jobs
          assert_performed_jobs(1, only: MailDeliveryJob)
        end

        should "not send an email if an account with the email doesn't exist" do
          post password_reset_path, params: { user: { name: "foobar@gmail.com" }}

          assert_redirected_to password_reset_path
          assert_no_enqueued_emails
          assert_equal(false, UserEvent.password_reset_request.exists?)
        end
      end

      context "for an account identified by a username" do
        should "send a password reset email if the account exists and has a verified email address" do
          @user = create(:user, email_address: create(:email_address, address: "Foo.Bar+nospam@Googlemail.com", is_verified: true))
          post password_reset_path, params: { user: { name: @user.name }}

          assert_redirected_to password_reset_path
          assert_equal(true, @user.user_events.password_reset_request.exists?(login_session_id: nil))
          assert_enqueued_email_with UserMailer.with_request(request), :password_reset, args: [@user], queue: "default"
          perform_enqueued_jobs
          assert_performed_jobs(1, only: MailDeliveryJob)
        end

        should "send a password reset email if the account exists and has an unverified email address" do
          @user = create(:user, email_address: create(:email_address, address: "Foo.Bar+nospam@Googlemail.com", is_verified: false))
          post password_reset_path, params: { user: { name: @user.name }}

          assert_redirected_to password_reset_path
          assert_equal(true, @user.user_events.password_reset_request.exists?(login_session_id: nil))
          assert_enqueued_email_with UserMailer.with_request(request), :password_reset, args: [@user], queue: "default"
          perform_enqueued_jobs
          assert_performed_jobs(1, only: MailDeliveryJob)
        end

        should "not send an email if the user doesn't have an email address" do
          @user = create(:user)
          post password_reset_path, params: { user: { name: @user.name }}

          assert_redirected_to password_reset_path
          assert_no_enqueued_emails
          assert_equal(true, @user.user_events.password_reset_request.exists?(login_session_id: nil))
        end

        should "not send an email if the user does not exist" do
          post password_reset_path, params: { user: { name: "qoi23oti" }}

          assert_redirected_to password_reset_path
          assert_no_enqueued_emails
          assert_equal(false, UserEvent.password_reset_request.exists?)
        end
      end

      should "not send an email or return an error when the name isn't a string" do
        user = create(:user, :with_email)

        post password_reset_path, params: { user: { name: [user.name] }}
        assert_redirected_to password_reset_path

        post password_reset_path, params: { user: { name: { a: user.name }}}
        assert_redirected_to password_reset_path

        assert_no_enqueued_emails
        assert_equal(false, user.user_events.password_reset_request.exists?)
      end
    end

    context "edit action" do
      should "show the edit password form when given a valid signed_id" do
        @user = create(:user)
        get edit_password_reset_path(user: { signed_id: @user.generate_token_for(:password_reset) })

        assert_response :success
        assert_select "input[name='user[password]']"
        assert_select "input[name='user[verification_code]']", count: 0
      end

      should "show the edit password form when a user with 2FA gives a valid signed_id" do
        @user = create(:user_with_2fa)
        get edit_password_reset_path(user: { signed_id: @user.generate_token_for(:password_reset) })

        assert_response :success
        assert_select "input[name='user[password]']"
        assert_select "input[name='user[verification_code]']"
      end

      should "not show the edit password form when not given a signed_id" do
        @user = create(:user)
        get edit_password_reset_path

        assert_redirected_to password_reset_path
      end

      should "not show the edit password form when given an expired signed_id" do
        @user = create(:user)
        token = @user.generate_token_for(:password_reset)

        travel 31.minutes
        get edit_password_reset_path(user: { signed_id: token })

        assert_redirected_to password_reset_path
      end

      should "not show the edit password form after the user's password has changed" do
        @user = create(:user)
        token = @user.generate_token_for(:password_reset)
        @user.update!(password: "new_password", password_confirmation: "new_password")

        get edit_password_reset_path(user: { signed_id: token })

        assert_redirected_to password_reset_path
      end

      should "not show the edit password form when given an invalid signed_id" do
        @user = create(:user)
        get edit_password_reset_path(user: { signed_id: "invalid" })

        assert_redirected_to password_reset_path
      end

      should "not show the edit password form when the user is already logged in as another user" do
        @user = create(:user)
        get_auth edit_password_reset_path(user: { signed_id: @user.generate_token_for(:password_reset) }), create(:user)

        assert_redirected_to profile_path
      end
    end

    should "return an error for invalid user params" do
      get edit_password_reset_path(user: "foo")
      assert_response 400

      post password_reset_path, params: { user: "foo" }
      assert_response 400

      put password_reset_path, params: { user: "foo" }
      assert_response 400
    end

    should "return an error for an invalid signed_id param" do
      get edit_password_reset_path(user: { signed_id: ["x"] })
      assert_response 400

      put password_reset_path, params: { user: { signed_id: 1 }}, as: :json
      assert_response 400
    end

    context "update action" do
      context "for a user without 2FA enabled" do
        setup do
          @user = create(:user, password: "old_password")
        end

        should "change the user's password when given a valid new password" do
          freeze_time
          put password_reset_path(user: { signed_id: @user.generate_token_for(:password_reset), password: "password", password_confirmation: "password" })

          assert_redirected_to @user
          assert_equal(@user.id, session[:user_id])
          assert_equal(true, @user.reload.authenticate_password("password"))
          assert_equal(true, @user.user_events.login.exists?(login_session_id: @user.login_sessions.last.login_id))
          assert_equal(true, @user.user_events.password_reset.exists?(login_session_id: nil))
          assert_equal(true, @user.login_sessions.exists?)

          assert_equal(@user.id, session[:user_id])
          assert_equal(@user.login_sessions.last.login_id, session[:login_id])
          assert_nil(session[:last_authenticated_at])
        end

        should "log in an approver and make them enable 2FA when 2FA is required" do
          Danbooru.config.stubs(:require_2fa_for_approvers?).returns(true)
          @approver = create(:approver_user)

          put password_reset_path(user: { signed_id: @approver.generate_token_for(:password_reset), password: "password", password_confirmation: "password" })
          assert_equal(@approver.id, session[:user_id])

          follow_redirect!
          assert_redirected_to edit_user_totp_path(@approver)
        end

        should "email the user when their password is reset" do
          create(:email_address, user: @user, address: "bob@ogres.net")
          perform_enqueued_jobs(only: MailDeliveryJob) do
            put password_reset_path(user: { signed_id: @user.generate_token_for(:password_reset), password: "xxxxxxx1", password_confirmation: "xxxxxxx1" })
          end

          assert_redirected_to @user
          assert_equal([["bob@ogres.net"]], ActionMailer::Base.deliveries.map(&:to))
          assert_match(/password was changed/, ActionMailer::Base.deliveries.last.subject)
        end

        should "revoke the user's existing login sessions" do
          @old_session = create(:login_session, user: @user)
          put password_reset_path(user: { signed_id: @user.generate_token_for(:password_reset), password: "password", password_confirmation: "password" })

          assert_redirected_to @user
          assert_equal(true, @old_session.reload.revoked?)
          assert_equal(true, @user.login_sessions.find_by!(login_id: session[:login_id]).active?)
        end

        should "not change the user's password to a password that was in a data breach" do
          Danbooru.config.stubs(:pwned_passwords_enabled?).returns(true)

          put password_reset_path(user: { signed_id: @user.generate_token_for(:password_reset), password: "password", password_confirmation: "password" })

          assert_response :success
          assert_match(/Password has appeared in a data breach/, response.body)
          assert_nil(session[:user_id])
          assert_equal(true, @user.reload.authenticate_password("old_password"))
          assert_equal(false, @user.user_events.password_reset.exists?)
        end

        should "not change the user's password when the passwords don't match" do
          put password_reset_path(user: { signed_id: @user.generate_token_for(:password_reset), password: "password", password_confirmation: "wrong" })

          assert_response :success
          assert_no_enqueued_emails
          assert_nil(session[:user_id])
          assert_equal(false, @user.reload.authenticate_password("password"))
          assert_equal(false, @user.user_events.login.exists?)
          assert_equal(false, @user.user_events.password_reset.exists?)
          assert_equal(false, @user.login_sessions.exists?)

          assert_nil(session[:user_id])
          assert_nil(session[:login_id])
          assert_nil(session[:last_authenticated_at])
        end

        should "not change the user's password when the new password is blank" do
          put password_reset_path(user: { signed_id: @user.generate_token_for(:password_reset), password: "", password_confirmation: "" })

          assert_response :success
          assert_nil(session[:user_id])
          assert_equal(true, @user.reload.authenticate_password("old_password"))
          assert_equal(false, @user.user_events.password_reset.exists?)
        end

        should "not change the user's password when the new password is missing" do
          put password_reset_path(user: { signed_id: @user.generate_token_for(:password_reset) })

          assert_response :success
          assert_nil(session[:user_id])
          assert_equal(true, @user.reload.authenticate_password("old_password"))
          assert_equal(false, @user.user_events.password_reset.exists?)
        end

        should "not change the user's password when the new password is an array" do
          put password_reset_path(user: { signed_id: @user.generate_token_for(:password_reset), password: ["a"] * 8, password_confirmation: ["a"] * 8 })

          assert_response :success
          assert_nil(session[:user_id])
          assert_equal(true, @user.reload.authenticate_password("old_password"))
          assert_equal(false, @user.user_events.password_reset.exists?)
        end

        should "not change the user's password when the password confirmation is missing" do
          put password_reset_path(user: { signed_id: @user.generate_token_for(:password_reset), password: "password" })

          assert_response :success
          assert_nil(session[:user_id])
          assert_equal(true, @user.reload.authenticate_password("old_password"))
          assert_equal(false, @user.user_events.password_reset.exists?)
        end

        should "not change the user's password when not given a signed_id" do
          put password_reset_path(user: { password: "password", password_confirmation: "password" })

          assert_redirected_to password_reset_path
          assert_nil(session[:user_id])
          assert_equal(false, @user.reload.authenticate_password("password"))
          assert_equal(false, @user.user_events.login.exists?)
          assert_equal(false, @user.user_events.password_reset.exists?)
          assert_equal(false, @user.login_sessions.exists?)

          assert_nil(session[:user_id])
          assert_nil(session[:login_id])
          assert_nil(session[:last_authenticated_at])
        end

        should "not change the user's password when given an expired signed_id" do
          token = @user.generate_token_for(:password_reset)
          travel 31.minutes
          put password_reset_path(user: { signed_id: token, password: "password", password_confirmation: "password" })

          assert_redirected_to password_reset_path
          assert_nil(session[:user_id])
          assert_equal(false, @user.reload.authenticate_password("password"))
          assert_equal(false, @user.user_events.login.exists?)
          assert_equal(false, @user.user_events.password_reset.exists?)
          assert_equal(false, @user.login_sessions.exists?)

          assert_nil(session[:user_id])
          assert_nil(session[:login_id])
          assert_nil(session[:last_authenticated_at])
        end

        should "not change the user's password when the reset link was already used" do
          token = @user.generate_token_for(:password_reset)
          put password_reset_path(user: { signed_id: token, password: "password", password_confirmation: "password" })
          assert_redirected_to @user

          reset!
          put password_reset_path(user: { signed_id: token, password: "password2", password_confirmation: "password2" })

          assert_redirected_to password_reset_path
          assert_nil(session[:user_id])
          assert_equal(true, @user.reload.authenticate_password("password"))
          assert_equal(1, @user.user_events.password_reset.count)
        end

        should "not change the user's password when given an invalid signed_id" do
          put password_reset_path(user: { signed_id: "invalid", password: "password", password_confirmation: "password" })

          assert_redirected_to password_reset_path
          assert_nil(session[:user_id])
          assert_equal(false, @user.reload.authenticate_password("password"))
          assert_equal(false, @user.user_events.login.exists?)
          assert_equal(false, @user.user_events.password_reset.exists?)
          assert_equal(false, @user.login_sessions.exists?)

          assert_nil(session[:user_id])
          assert_nil(session[:login_id])
          assert_nil(session[:last_authenticated_at])
        end

        should "not change the user's password when the user is already logged in as another user" do
          @user2 = create(:user)
          put_auth password_reset_path(user: { signed_id: @user.generate_token_for(:password_reset), password: "password", password_confirmation: "password" }), @user2

          assert_redirected_to profile_path
          assert_equal(@user2.id, session[:user_id])
          assert_equal(false, @user.reload.authenticate_password("password"))
          assert_equal(false, @user.user_events.login.exists?)
          assert_equal(false, @user.user_events.password_reset.exists?)
          assert_equal(false, @user.login_sessions.exists?)

          assert_equal(@user2.id, session[:user_id])
          assert_equal(@user2.login_sessions.last.login_id, session[:login_id])
        end
      end

      should "be limited to 10 attempts per IP, then 1 per minute" do
        @user = create(:user)
        params = { user: { signed_id: @user.generate_token_for(:password_reset), password: "abcdefgh", password_confirmation: "wrong" }}
        Danbooru.config.stubs(:rate_limits_enabled?).returns(true)
        freeze_time

        10.times do
          put password_reset_path, params: params
          assert_response :success
        end

        put password_reset_path, params: params
        assert_response 429

        travel 30.seconds
        put password_reset_path, params: params
        assert_response 429

        travel 2.minutes
        put password_reset_path, params: params
        assert_response :success
      end

      context "for a user with 2FA enabled" do
        setup do
          @user = create(:user_with_2fa, password: "old_password")
        end

        should "change the user's password when the verification code is correct" do
          freeze_time
          put password_reset_path(user: { signed_id: @user.generate_token_for(:password_reset), password: "password", password_confirmation: "password", verification_code: @user.totp.code })

          assert_redirected_to @user
          assert_equal(true, @user.reload.authenticate_password("password"))
          assert_equal(true, @user.user_events.login.exists?(login_session_id: @user.login_sessions.last.login_id))
          assert_equal(true, @user.user_events.password_reset.exists?(login_session_id: nil))
          assert_equal(true, @user.login_sessions.exists?)

          assert_equal(@user.id, session[:user_id])
          assert_equal(@user.login_sessions.last.login_id, session[:login_id])
          assert_nil(session[:last_authenticated_at])
        end

        should "not change the user's password when the verification code has already been used" do
          freeze_time
          code = @user.totp.code

          put password_reset_path(user: { signed_id: @user.generate_token_for(:password_reset), password: "password", password_confirmation: "password", verification_code: code })
          assert_redirected_to @user

          reset! # start a new session
          put password_reset_path(user: { signed_id: @user.reload.generate_token_for(:password_reset), password: "password2", password_confirmation: "password2", verification_code: code })

          assert_response :success
          assert_match(/has already been used/, response.body)
          assert_nil(session[:user_id])
          assert_equal(true, @user.reload.authenticate_password("password"))
          assert_equal(true, @user.user_events.totp_failed_reauthenticate.exists?)
        end

        should "not use up the verification code when the new password is invalid" do
          freeze_time
          code = @user.totp.code

          put password_reset_path(user: { signed_id: @user.generate_token_for(:password_reset), password: "password", password_confirmation: "wrong", verification_code: code })
          assert_response :success

          put password_reset_path(user: { signed_id: @user.reload.generate_token_for(:password_reset), password: "password", password_confirmation: "password", verification_code: code })

          assert_redirected_to @user
          assert_equal(true, @user.reload.authenticate_password("password"))
        end

        should "change the user's password when the backup code is correct" do
          backup_code = @user.backup_codes.first

          freeze_time
          put password_reset_path(user: { signed_id: @user.generate_token_for(:password_reset), password: "password", password_confirmation: "password", verification_code: backup_code })

          assert_redirected_to @user
          assert_equal(true, @user.reload.authenticate_password("password"))
          assert_equal(true, @user.user_events.login.exists?(login_session_id: @user.login_sessions.last.login_id))
          assert_equal(true, @user.user_events.password_reset.exists?(login_session_id: nil))
          assert_equal(true, @user.login_sessions.exists?)
          assert_equal(false, @user.backup_codes.include?(backup_code))

          assert_equal(@user.id, session[:user_id])
          assert_equal(@user.login_sessions.last.login_id, session[:login_id])
          assert_nil(session[:last_authenticated_at])
        end

        should "not change the user's password when the verification code is incorrect" do
          put password_reset_path(user: { signed_id: @user.generate_token_for(:password_reset), password: "password", password_confirmation: "password", verification_code: "wrong" })

          assert_response :success
          assert_equal(false, @user.reload.authenticate_password("password"))
          assert_equal(false, @user.user_events.login.exists?)
          assert_equal(false, @user.user_events.password_reset.exists?)
          assert_equal(false, @user.login_sessions.exists?)
          assert_equal(true, @user.user_events.totp_failed_reauthenticate.exists?(login_session_id: nil))

          assert_nil(session[:user_id])
          assert_nil(session[:login_id])
          assert_nil(session[:last_authenticated_at])
        end

        should "not change the user's password if the account has made too many 2FA attempts" do
          User.any_instance.stubs(:limit_2fa_attempts!).raises(RateLimiter::RateLimitError)

          put password_reset_path(user: { signed_id: @user.generate_token_for(:password_reset), password: "password", password_confirmation: "password", verification_code: @user.totp.code })

          assert_response 429
          assert_equal(false, @user.reload.authenticate_password("password"))
          assert_nil(session[:user_id])
        end

        should "not spend a backup code when the new password is invalid" do
          backup_code = @user.backup_codes.first
          put password_reset_path(user: { signed_id: @user.generate_token_for(:password_reset), password: "password", password_confirmation: "12345", verification_code: backup_code })

          assert_response :success
          assert_equal(false, @user.reload.authenticate_password("password"))
          assert_equal(false, @user.user_events.login.exists?)
          assert_equal(false, @user.user_events.password_reset.exists?)
          assert_equal(false, @user.login_sessions.exists?)
          assert_equal(true, @user.backup_codes.include?(backup_code))

          assert_nil(session[:user_id])
          assert_nil(session[:login_id])
          assert_nil(session[:last_authenticated_at])
        end
      end

      context "for the system user" do
        should "not change the user's password" do
          @user = create(:user, password: "old_password")
          Danbooru.config.stubs(:system_user).returns(@user.name)
          assert_no_changes -> { @user.reload.bcrypt_password_hash } do
            put password_reset_path(user: { signed_id: @user.generate_token_for(:password_reset), password: "password", password_confirmation: "password" })
          end

          assert_response :success
          assert_nil(session[:user_id])
          assert_equal(false, @user.user_events.password_reset.exists?)
          assert_equal(false, @user.login_sessions.exists?)
        end
      end

      context "for a deleted user" do
        should "not change the user's password" do
          @user = create(:user, is_deleted: true, password: "old_password")
          put password_reset_path(user: { signed_id: @user.generate_token_for(:password_reset), password: "password", password_confirmation: "password" })

          assert_response :success
          assert_nil(session[:user_id])
          assert_equal(false, @user.reload.authenticate_password("password"))
          assert_equal(false, @user.user_events.login.exists?)
          assert_equal(false, @user.user_events.password_reset.exists?)
          assert_equal(false, @user.login_sessions.exists?)

          assert_nil(session[:user_id])
          assert_nil(session[:login_id])
          assert_nil(session[:last_authenticated_at])
        end
      end
    end
  end
end
