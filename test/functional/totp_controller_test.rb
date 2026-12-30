require "test_helper"

class TOTPControllerTest < ActionDispatch::IntegrationTest
  context "the TOTP controller" do
    context "edit action" do
      context "for a user with 2FA enabled" do
        should "work for the user" do
          @user = create(:user_with_2fa)
          get_auth edit_user_totp_path(user_id: @user.id), @user, reauthenticate: true

          assert_response :success
          assert_equal("no-store", response.headers["Cache-Control"])
        end

        should "not show the current 2FA secret" do
          @user = create(:user_with_2fa)
          get_auth edit_user_totp_path(user_id: @user.id), @user, reauthenticate: true

          assert_response :success
          assert_not_includes(response.body, @user.totp_secret)
        end

        should "not show the current 2FA secret in the API" do
          @user = create(:user_with_2fa)
          get_auth edit_user_totp_path(user_id: @user.id, format: :json), @user, reauthenticate: true

          assert_response :success
          assert_not_includes(response.body, @user.totp_secret)
        end

        should "not allow a user to view a different user's 2FA edit page" do
          @user = create(:user_with_2fa)
          get_auth edit_user_totp_path(user_id: @user.id), create(:user), reauthenticate: true

          assert_response 403
        end
      end

      context "for a user with 2FA disabled" do
        should "show a QR code and an Enable button" do
          @user = create(:user)
          get_auth edit_user_totp_path(user_id: @user.id), @user, reauthenticate: true

          assert_response :success
          assert_select "#c-totp .card svg"
          assert_select "form[action='#{user_totp_path(@user)}'] input[type=submit][value=Enable]"
          assert_select "input[type=submit][value=Disable]", count: 0
        end

        should "not allow a user to view a different user's 2FA edit page" do
          @user = create(:user)
          get_auth edit_user_totp_path(user_id: @user.id), create(:user), reauthenticate: true

          assert_response 403
        end
      end

      context "for a user who hasn't authenticated recently" do
        should "redirect to the confirm password page" do
          @user = create(:user)

          travel_to(1.day.ago) { login_as(@user) }
          get edit_user_totp_path(user_id: @user.id)

          assert_redirected_to confirm_password_session_path(url: edit_user_totp_path(user_id: @user.id))
        end
      end
    end

    context "update action" do
      context "when given the correct verification code" do
        should "allow a user to enable 2FA" do
          @user = create(:user)
          @totp = TOTP.new(username: @user.name)

          put_auth user_totp_path(user_id: @user), @user, params: { totp: { signed_secret: @totp.signed_secret, verification_code: @totp.code }}, reauthenticate: true

          assert_redirected_to user_backup_codes_path(@user, continue: true)
          assert_equal(true, @user.reload.totp.present?)
          assert_equal(true, @user.totp_secret.present?)
          assert_equal(true, @user.backup_codes.present?)
          assert_equal(true, @user.user_events.totp_enable.exists?(login_session_id: @user.login_sessions.last.login_id))
        end

        should "email the user when 2FA is changed" do
          @user = create(:user_with_2fa, email_address: build(:email_address, is_verified: false))
          @totp = TOTP.new(username: @user.name)

          perform_enqueued_jobs(only: MailDeliveryJob) do
            put_auth user_totp_path(user_id: @user), @user, params: { totp: { signed_secret: @totp.signed_secret, verification_code: @totp.code }}, reauthenticate: true
          end

          assert_equal(1, ActionMailer::Base.deliveries.size)
          assert_match(/authentication was changed/, ActionMailer::Base.deliveries.last.subject)
        end

        should "allow a user with 2FA enabled to replace their 2FA secret" do
          @user = create(:user_with_2fa)
          @old_secret = @user.totp_secret
          @totp = TOTP.new(username: @user.name)

          put_auth user_totp_path(user_id: @user), @user, params: { totp: { signed_secret: @totp.signed_secret, verification_code: @totp.code }}, reauthenticate: true

          assert_redirected_to user_backup_codes_path(@user, continue: true)
          assert_equal(@totp.secret, @user.reload.totp_secret)
          assert_not_equal(@old_secret, @user.totp_secret)
          assert_equal(true, @user.user_events.totp_update.exists?)
          assert_equal("Two-factor authentication updated", flash[:notice])
        end

        should "replace the backup codes and log the user out on all other devices when replacing the 2FA secret" do
          @user = create(:user)
          login_as(@user, reauthenticate: true)
          @user.update!(totp_secret: TOTP.generate_secret, backup_codes: [1, 2, 3])
          @totp = TOTP.new(username: @user.name)
          @other_session = create(:login_session, user: @user)

          put user_totp_path(user_id: @user), params: { totp: { signed_secret: @totp.signed_secret, verification_code: @totp.code }}

          assert_redirected_to user_backup_codes_path(@user, continue: true)
          assert_equal(@totp.secret, @user.reload.totp_secret)
          assert_empty(@user.backup_codes & [1, 2, 3])
          assert_equal(true, @other_session.reload.revoked?)
          assert_equal(true, @user.login_sessions.find_by!(login_id: session[:login_id]).active?)
        end

        should "let approvers with an invalid name enable 2FA before changing their name" do
          Danbooru.config.stubs(:require_2fa_for_approvers?).returns(true)
          @user = create(:approver_user)
          login_as(@user, reauthenticate: true)
          @user.update_columns(name: "foo__bar") # rubocop:disable Rails/SkipsModelValidations

          get edit_user_totp_path(@user)
          assert_response :success

          @totp = TOTP.new(username: @user.name)
          put user_totp_path(@user), params: { totp: { signed_secret: @totp.signed_secret, verification_code: @totp.code }}
          follow_redirect!
          assert_response :success
          assert_select "#c-totp pre"

          get posts_path
          assert_redirected_to change_name_user_path(@user)
        end

        should "not allow the code used to enable 2FA to be used again" do
          @user = create(:user, password: "password")
          @totp = TOTP.new(username: @user.name)
          freeze_time

          put_auth user_totp_path(user_id: @user), @user, params: { totp: { signed_secret: @totp.signed_secret, verification_code: @totp.code }}, reauthenticate: true
          assert_redirected_to user_backup_codes_path(@user, continue: true)

          post reauthenticate_session_path, params: { session: { password: "password", verification_code: @totp.code }}

          assert_response :success
          assert_equal(true, @user.user_events.totp_failed_reauthenticate.exists?)
          assert_equal(false, @user.user_events.totp_reauthenticate.exists?)
        end

        should "not accept a used code when saving the same secret again" do
          @user = create(:user, password: "password")
          @totp = TOTP.new(username: @user.name)
          freeze_time
          params = { totp: { signed_secret: @totp.signed_secret, verification_code: @totp.code }}

          put_auth user_totp_path(user_id: @user), @user, params: params, reauthenticate: true
          assert_redirected_to user_backup_codes_path(@user, continue: true)

          put user_totp_path(user_id: @user), params: params
          assert_response :success
          assert_match(/has already been used/, response.body)
          assert_equal(false, @user.user_events.totp_update.exists?)
        end

        should "log the user out on all other devices" do
          @user = create(:user)
          @totp = TOTP.new(username: @user.name)
          login_as(@user, reauthenticate: true)
          @other_session = create(:login_session, user: @user)

          put user_totp_path(user_id: @user), params: { totp: { signed_secret: @totp.signed_secret, verification_code: @totp.code }}

          assert_redirected_to user_backup_codes_path(@user, continue: true)
          assert_equal(true, @other_session.reload.revoked?)
          assert_equal(true, @user.login_sessions.find_by!(login_id: session[:login_id]).active?)
        end

        should "not allow a user to enable 2FA with a secret generated for another user" do
          @user = create(:user)
          @totp = TOTP.new(username: create(:user).name)

          put_auth user_totp_path(user_id: @user), @user, params: { totp: { signed_secret: @totp.signed_secret, verification_code: @totp.code }}, reauthenticate: true

          assert_response 403
          assert_equal(false, @user.reload.totp.present?)
          assert_nil(@user.totp_secret)
          assert_equal(false, @user.user_events.totp_enable.exists?)
        end

        should "return 400 for a signed_secret that's missing or isn't a single value" do
          @user = create(:user)
          @totp = TOTP.new(username: @user.name)
          login_as(@user, reauthenticate: true)

          put user_totp_path(user_id: @user), params: { totp: { verification_code: @totp.code }}
          assert_response 400

          put user_totp_path(user_id: @user), params: { totp: { signed_secret: [@totp.signed_secret], verification_code: @totp.code }}
          assert_response 400

          put user_totp_path(user_id: @user), params: { totp: { signed_secret: { a: @totp.signed_secret }, verification_code: @totp.code }}
          assert_response 400

          assert_equal(false, @user.reload.totp.present?)
        end

        should "not enable 2FA for a signed_secret that isn't a string" do
          @user = create(:user)

          put_auth user_totp_path(user_id: @user), @user, params: { totp: { signed_secret: 1, verification_code: "123456" }}, as: :json, reauthenticate: true

          assert_response 403
          assert_equal(false, @user.reload.totp.present?)
        end

        should "not allow a user to enable 2FA for another user" do
          @user = create(:user)
          @totp = TOTP.new(username: @user.name)

          put_auth user_totp_path(user_id: @user), create(:user), params: { totp: { signed_secret: @totp.signed_secret, verification_code: @totp.code }}, reauthenticate: true

          assert_response 403
          assert_equal(false, @user.reload.totp.present?)
          assert_nil(@user.totp_secret)
          assert_nil(@user.backup_codes)
          assert_equal(false, @user.user_events.totp_enable.exists?)
        end

        should "redirect to the confirm password page if the user hasn't authenticated recently" do
          @user = create(:user)

          travel_to(1.day.ago) { login_as(@user) }
          put user_totp_path(user_id: @user.id)

          assert_redirected_to confirm_password_session_path(url: user_totp_path(user_id: @user.id))
          assert_equal(false, @user.reload.totp.present?)
          assert_nil(@user.totp_secret)
          assert_nil(@user.backup_codes)
          assert_equal(false, @user.user_events.totp_enable.exists?)
        end
      end

      context "when given an incorrect verification code" do
        should "not enable 2FA" do
          @user = create(:user)
          @totp = TOTP.new(username: @user.name)

          put_auth user_totp_path(user_id: @user), @user, params: { totp: { signed_secret: @totp.signed_secret, verification_code: "invalid" }}, reauthenticate: true

          assert_response :success
          assert_equal(false, @user.reload.totp.present?)
          assert_nil(@user.totp_secret)
          assert_nil(@user.backup_codes)
          assert_equal(false, @user.user_events.totp_enable.exists?)
        end

        should "not enable 2FA when the code is an array or hash" do
          @user = create(:user)
          @totp = TOTP.new(username: @user.name)

          put_auth user_totp_path(user_id: @user, format: :json), @user, params: { totp: { signed_secret: @totp.signed_secret, verification_code: [@totp.code] }}, reauthenticate: true
          assert_response 422
          assert_equal(["is incorrect"], response.parsed_body.dig("errors", "verification_code"))

          put_auth user_totp_path(user_id: @user, format: :json), @user, params: { totp: { signed_secret: @totp.signed_secret, verification_code: { a: @totp.code }}}
          assert_response 422
          assert_equal(["is incorrect"], response.parsed_body.dig("errors", "verification_code"))

          assert_equal(false, @user.reload.totp.present?)
        end

        should "not replace the 2FA secret for a user with 2FA enabled" do
          @user = create(:user_with_2fa)
          @old_secret = @user.totp_secret
          @totp = TOTP.new(username: @user.name)

          put_auth user_totp_path(user_id: @user), @user, params: { totp: { signed_secret: @totp.signed_secret, verification_code: "invalid" }}, reauthenticate: true

          assert_response :success
          assert_equal(@old_secret, @user.reload.totp_secret)
          assert_equal(false, @user.user_events.totp_update.exists?)
          assert_not_includes(response.body, @old_secret)
        end
      end
    end

    context "destroy action" do
      should "allow a user to disable 2FA" do
        @user = create(:user_with_2fa)

        delete_auth user_totp_path(user_id: @user), @user, reauthenticate: true

        assert_redirected_to settings_path
        assert_equal(false, @user.reload.totp.present?)
        assert_nil(@user.totp_secret)
        assert_nil(@user.backup_codes)
        assert_equal(true, @user.user_events.totp_disable.exists?(login_session_id: @user.login_sessions.last.login_id))
      end

      should "not allow an approver to disable 2FA when it's required" do
        Danbooru.config.stubs(:require_2fa_for_approvers?).returns(true)
        @user = create(:approver_user, :with_2fa)
        login_as(@user, reauthenticate: true)

        get edit_user_totp_path(user_id: @user)
        assert_response :success
        assert_select "input[type=submit][value=Replace]"
        assert_select "input[type=submit][value=Disable]", count: 0

        delete user_totp_path(user_id: @user)
        assert_response 403
        assert_equal(true, @user.reload.has_2fa?)
      end

      should "email the user when 2FA is disabled" do
        @user = create(:user_with_2fa, email_address: build(:email_address))

        perform_enqueued_jobs(only: MailDeliveryJob) do
          delete_auth user_totp_path(user_id: @user), @user, reauthenticate: true
        end

        assert_equal(1, ActionMailer::Base.deliveries.size)
        assert_match(/authentication was disabled/, ActionMailer::Base.deliveries.last.subject)
      end

      should "limit emails about other changes, but still email the user when 2FA is disabled" do
        @user = create(:user_with_2fa, email_address: build(:email_address))
        login_as(@user, reauthenticate: true)
        Danbooru.config.stubs(:rate_limits_enabled?).returns(true)

        5.times { post api_keys_path, params: { api_key: { name: "blah" }} }
        assert_equal(5, @user.api_keys.count)
        assert_enqueued_emails 3

        clear_enqueued_jobs
        perform_enqueued_jobs(only: MailDeliveryJob) { delete user_totp_path(user_id: @user) }

        assert_equal(false, @user.reload.has_2fa?)
        assert_match(/authentication was disabled/, ActionMailer::Base.deliveries.sole.subject)
      end

      should "not allow a user to disable 2FA for another user" do
        @user = create(:user_with_2fa)

        delete_auth user_totp_path(user_id: @user), create(:user), reauthenticate: true

        assert_response 403
        assert_equal(true, @user.reload.totp.present?)
        assert_equal(true, @user.totp_secret.present?)
        assert_equal(true, @user.backup_codes.present?)
        assert_equal(false, @user.user_events.totp_disable.exists?)
      end

      should "redirect to the confirm password page if the user hasn't authenticated recently" do
        @user = create(:user_with_2fa)

        travel_to(1.day.ago) { login_as(@user) }
        delete user_totp_path(user_id: @user.id)

        assert_redirected_to confirm_password_session_path(url: user_totp_path(user_id: @user.id))
        assert_equal(true, @user.reload.totp.present?)
        assert_equal(true, @user.totp_secret.present?)
        assert_equal(true, @user.backup_codes.present?)
        assert_equal(false, @user.user_events.totp_disable.exists?)
      end
    end
  end
end
