require "test_helper"

class EmailsControllerTest < ActionDispatch::IntegrationTest
  include UsersHelper

  context "EmailsController:" do
    setup do
      @user = create(:user, email_address: build(:email_address, { address: "bob@ogres.net", is_verified: false }))
      @other_user = create(:user, email_address: build(:email_address, { address: "alice@ogres.net", is_verified: false }))
      @restricted_user = create(:restricted_user, email_address: build(:email_address, { is_verified: false }))
    end

    context "#index" do
      should "return 422 for true/false params that aren't true or false" do
        get_auth emails_path, create(:superadmin_user), reauthenticate: true, params: { search: { is_restricted: "abc" }}, as: :json
        assert_response 422
        assert_equal("is_restricted must be true or false", response.parsed_body["message"])
      end

      should "not let regular users see emails belonging to other users" do
        get_auth emails_path, @user, reauthenticate: true
        assert_response 403
      end

      should "not let mods or admins list emails" do
        get_auth emails_path, create(:moderator_user), reauthenticate: true
        assert_response 403

        get_auth emails_path(format: :json), create(:admin_user), reauthenticate: true
        assert_response 403
      end

      should "let superadmins see emails belonging to themselves and all users below superadmin level" do
        @superadmin1 = create(:user_with_2fa, level: User::Levels::SUPERADMIN, email_address: build(:email_address))
        @superadmin2 = create(:user_with_2fa, level: User::Levels::SUPERADMIN, email_address: build(:email_address))

        get_auth emails_path, @superadmin1, reauthenticate: true

        assert_response :success
        assert_equal("no-store", response.headers["Cache-Control"])
        assert_select "#email-address-#{@user.email_address.id}", count: 1
        assert_select "#email-address-#{@other_user.email_address.id}", count: 1
        assert_select "#email-address-#{@superadmin1.email_address.id}", count: 1
        assert_select "#email-address-#{@superadmin2.email_address.id}", count: 0
      end

      should "search for disposable email addresses" do
        @user.email_address.update!(address: "user@gmail.com")
        @other_user.email_address.update!(address: "user@mailinator.com")
        ids = [@user.email_address.id, @other_user.email_address.id].join(",")

        login_as(create(:superadmin_user), reauthenticate: true)
        get emails_path, params: { search: { id: ids, is_restricted: "true" }}, as: :json
        assert_equal(["user@mailinator.com"], response.parsed_body.pluck("address"))

        get emails_path, params: { search: { id: ids, is_restricted: "false" }}, as: :json
        assert_equal(["user@gmail.com"], response.parsed_body.pluck("address"))
      end

      should "treat underscores literally in the links that search for an address" do
        email = create(:email_address, address: "foo_bar@example.com")
        create(:email_address, address: "fooxbar@example.com")
        login_as(create(:superadmin_user), reauthenticate: true)

        get emails_path
        assert_select "#email-address-#{email.id} a[href=?]", emails_path(search: { address_ilike: "foo_bar@example.com" })

        get emails_path(search: { address_ilike: "foo_bar@example.com" }, format: :json)
        assert_response :success
        assert_equal(["foo_bar@example.com"], response.parsed_body.pluck("address"))
      end

      should "require superadmins to confirm their password" do
        superadmin = create(:superadmin_user)

        get_auth emails_path, superadmin
        assert_redirected_to confirm_password_session_path(url: emails_path)

        get_auth emails_path(format: :json), superadmin
        assert_redirected_to confirm_password_session_path(url: emails_path(format: :json))
      end

      should "not let anonymous users see emails" do
        get emails_path
        assert_response 403
      end

      should "not work with an API key" do
        superadmin = create(:superadmin_user)
        api_key = create(:api_key, user: superadmin, permitted_ip_addresses: ["5.6.7.8"])

        get emails_path(format: :json), headers: { REMOTE_ADDR: "5.6.7.8", HTTP_AUTHORIZATION: "Basic #{::Base64.strict_encode64("#{superadmin.name}:#{api_key.key}")}" }
        assert_redirected_to confirm_password_session_path(url: emails_path(format: :json))
      end

      should "not return more than 20 emails per page" do
        user_attributes = @user.attributes.slice(*User.column_names).except("id")
        user_ids = User.insert_all!(Array.new(20) { |n| { **user_attributes, name: "emailtest#{n}" } }).pluck("id") # rubocop:disable Rails/SkipsModelValidations
        EmailAddress.insert_all!(user_ids.map { |id| { user_id: id, address: "#{id}@ogres.net", normalized_address: "#{id}@ogres.net" } }) # rubocop:disable Rails/SkipsModelValidations

        get_auth emails_path(limit: 1000), create(:superadmin_user), as: :json, reauthenticate: true

        assert_response :success
        assert_equal(20, response.parsed_body.size)
      end

      should "be rate limited" do
        get_auth emails_path(format: :json), create(:superadmin_user), reauthenticate: true
        assert_response :success
        assert_rate_limit("emails:index", per_minute: 6, burst: 10)
      end
    end

    context "#show" do
      should "render" do
        get_auth user_email_path(@user), @user, as: :json, reauthenticate: true
        assert_response :success
        assert_equal("no-store", response.headers["Cache-Control"])
      end

      should "return 404 for a user without an email address when authorized" do
        @user.email_address.destroy!
        get_auth user_email_path(@user), @user, as: :json
        assert_response 404
      end

      should "show an email address by its ID" do
        get_auth email_path(@user.email_address), @user, as: :json
        assert_response :success
        assert_equal("bob@ogres.net", response.parsed_body["address"])

        get_auth email_path(@user.email_address), @other_user, as: :json
        assert_response 403
      end

      should "not show email addresses to other users" do
        get_auth user_email_path(@user), @other_user, as: :json
        assert_response 403
      end

      should "not show email addresses to higher-level users below moderator level" do
        get_auth user_email_path(@user), create(:contributor_user), as: :json
        assert_response 403
      end

      should "return 403 for an anonymous user whether or not the user has an email address" do
        get user_email_path(@user)
        assert_response 403

        @user.email_address.destroy!
        get user_email_path(@user)
        assert_response 403
      end

      should "return 403 for another user even when the target user has no email address" do
        @user.email_address.destroy!
        get_auth user_email_path(@user), @other_user, as: :json
        assert_response 403
      end

      should "return 404 for a moderator viewing a lower-level user without an email, and 403 for another moderator without an email" do
        @mod1 = create(:moderator_user)
        @mod2 = create(:moderator_user)
        @user.email_address.destroy!

        get_auth user_email_path(@user), @mod1, as: :json, reauthenticate: true
        assert_response 404

        get_auth user_email_path(@mod2), @mod1, as: :json
        assert_response 403
      end

      should "require mods to confirm their password to see another user's email" do
        mod = create(:user_with_2fa, level: User::Levels::MODERATOR, email_address: build(:email_address))

        get_auth user_email_path(@user, format: :json), mod
        assert_redirected_to confirm_password_session_path(url: user_email_path(@user, format: :json))

        get_auth email_path(@user.email_address, format: :json), mod
        assert_redirected_to confirm_password_session_path(url: email_path(@user.email_address, format: :json))

        get_auth user_email_path(mod, format: :json), mod
        assert_response :success

        get_auth user_email_path(@user, format: :json), mod, reauthenticate: true
        assert_response :success
        assert_equal("bob@ogres.net", response.parsed_body["address"])

        get_auth email_path(@user.email_address, format: :json), mod
        assert_response :success
        assert_equal("bob@ogres.net", response.parsed_body["address"])
      end

      should "only let API keys see the user's own email" do
        mod = create(:moderator_user, email_address: build(:email_address, address: "mod@ogres.net"))
        api_key = create(:api_key, user: mod, permitted_ip_addresses: ["5.6.7.8"])
        headers = { REMOTE_ADDR: "5.6.7.8", HTTP_AUTHORIZATION: "Basic #{::Base64.strict_encode64("#{mod.name}:#{api_key.key}")}" }

        get user_email_path(mod, format: :json), headers: headers
        assert_response :success
        assert_equal("mod@ogres.net", response.parsed_body["address"])

        get user_email_path(@user, format: :json), headers: headers
        assert_redirected_to confirm_password_session_path(url: user_email_path(@user, format: :json))

        get email_path(@user.email_address, format: :json), headers: headers
        assert_redirected_to confirm_password_session_path(url: email_path(@user.email_address, format: :json))
      end

      should "be rate limited when viewing other users' emails" do
        mod = create(:user_with_2fa, level: User::Levels::MODERATOR, email_address: build(:email_address))
        login_as(mod, reauthenticate: true)

        get user_email_path(@user, format: :json)
        assert_response :success
        assert_rate_limit("emails:show", per_minute: 6, burst: 10)

        get email_path(@other_user.email_address, format: :json)
        assert_response :success
        assert_rate_limit("emails:show", per_minute: 6, burst: 10)

        get user_email_path(mod, format: :json)
        assert_response :success
        assert_nil(response.headers["X-Rate-Limit"])
      end
    end

    context "#edit" do
      should "be rate limited when viewing other users' emails" do
        admin = create(:user_with_2fa, level: User::Levels::ADMIN, email_address: build(:email_address))
        login_as(admin, reauthenticate: true)

        get edit_user_email_path(@user)
        assert_response :success
        assert_rate_limit("emails:edit", per_minute: 6, burst: 10)

        get edit_user_email_path(admin)
        assert_response :success
        assert_nil(response.headers["X-Rate-Limit"])
      end

      should "return 404 for a nonexistent user" do
        get edit_user_email_path(0)
        assert_response 404

        get_auth edit_user_email_path(0), @user, reauthenticate: true
        assert_response 404
      end

      context "for a user who hasn't recently authenticated" do
        should "redirect to the confirm password page" do
          login_as(@user)
          travel_to 2.hours.from_now do
            get edit_user_email_path(@user)
          end

          assert_redirected_to confirm_password_session_path(url: edit_user_email_path(@user.id))
        end
      end

      context "for a user with an email address" do
        should "render" do
          get_auth edit_user_email_path(@user), @user, reauthenticate: true
          assert_equal true, @user.email_address.present?
          assert_response :success
        end
      end

      context "for a user without an email address" do
        should "render" do
          @user.email_address.destroy!
          @user.reload_email_address
          get_auth edit_user_email_path(@user), @user, reauthenticate: true

          assert_equal false, @user.email_address.present?
          assert_response :success
          assert_select "h1", text: "Change Email"
        end
      end

      context "for a restricted user" do
        should "explain why the account is restricted" do
          get_auth edit_user_email_path(@restricted_user), @restricted_user, reauthenticate: true

          assert_response :success
          assert_select "p", text: /Your account is restricted because you signed up from a proxy or VPN/
          assert_select "#verify-account-notice", count: 0
        end

        should "not blame a proxy if the account wasn't restricted for a suspicious signup" do
          @restricted_user.update!(requires_verification: false)
          get_auth edit_user_email_path(@restricted_user), @restricted_user, reauthenticate: true

          assert_response :success
          assert_select "p", text: "Your account is restricted."
        end

        should "say that a moderator has to approve the account when self-verification is disabled" do
          Danbooru.config.stubs(:self_verification_enabled?).returns(false)
          get_auth edit_user_email_path(@restricted_user), @restricted_user, reauthenticate: true

          assert_response :success
          assert_select "#a-edit p", text: /until a moderator approves your account/
          assert_select "#a-edit p", text: /until you add a verified email address/, count: 0
        end

        context "who was recently promoted from Restricted by verifying their email" do
          should "not show the delete button" do
            @restricted_user.email_address.update!(address: "test@gmail.com")
            get email_verification_url(@restricted_user)
            get_auth edit_user_email_path(@restricted_user), @restricted_user, reauthenticate: true

            assert_response :success
            assert_select "input[value=Delete]", count: 0
          end
        end

        context "who was promoted from Restricted more than a day ago" do
          should "show the delete button" do
            @restricted_user.email_address.update!(address: "test@gmail.com")
            get email_verification_url(@restricted_user)

            travel_to(25.hours.from_now) do
              get_auth edit_user_email_path(@restricted_user), @restricted_user, reauthenticate: true
            end

            assert_response :success
            assert_select "input[value=Delete]", count: 1
          end
        end

        context "who verified an untrustworthy email address" do
          should "show the delete button" do
            @restricted_user.email_address.update!(address: "test@mailinator.com")
            get email_verification_url(@restricted_user)
            get_auth edit_user_email_path(@restricted_user), @restricted_user, reauthenticate: true

            assert_response :success
            assert_select "input[value=Delete]", count: 1
          end
        end
      end

      context "for an unauthorized user" do
        should "return an error" do
          get_auth edit_user_email_path(@user), @other_user, reauthenticate: true
          assert_response 403
        end
      end

      context "for an admin editing another user's email address" do
        should "warn the admin about changing someone else's email address" do
          get_auth edit_user_email_path(create(:approver_user)), create(:admin_user), reauthenticate: true

          assert_response :success
          assert_select "h1", text: /Change Email: /
          assert_select "p", text: /Don't change someone's email address unless/
        end
      end

      context "for an admin editing a moderator's email address" do
        should "return an error" do
          get_auth edit_user_email_path(create(:moderator_user)), create(:admin_user), reauthenticate: true
          assert_response 403
        end
      end
    end

    context "#update" do
      context "for a user who hasn't recently authenticated" do
        should "redirect to the confirm password page" do
          login_as(@user)
          travel_to 2.hours.from_now do
            put user_email_path(@user), params: { email_address: { address: "abc@ogres.net" }}
          end

          assert_redirected_to confirm_password_session_path(url: user_email_path(@user.id))
          assert_equal("bob@ogres.net", @user.reload.email_address.address)
          assert_no_enqueued_jobs
          assert_equal(false, @user.user_events.email_change.exists?)
        end
      end

      context "for a request using the user's API key with another user's recently authenticated session" do
        should "fail" do
          api_key = create(:api_key, user: @user)
          login_as(@other_user, reauthenticate: true)
          put user_email_path(@user), as: :json, params: { email_address: { address: "new@danbooru.donmai.us" }}, headers: { HTTP_AUTHORIZATION: "Basic #{::Base64.strict_encode64("#{@user.name}:#{api_key.key}")}" }

          assert_response 401
          assert_equal("bob@ogres.net", @user.reload.email_address.address)
          assert_equal(false, @user.user_events.email_change.exists?)
        end
      end

      context "for an admin updating another user's email address" do
        should "allow changing a user's existing email address" do
          @admin = create(:admin_user)
          @user = create(:user, email_address: build(:email_address, { address: "old@danbooru.donmai.us", is_verified: true }))

          assert_no_difference("EmailAddress.count") do
            put_auth user_email_path(@user), @admin, params: { email_address: { address: "new@danbooru.donmai.us" }}, reauthenticate: true
          end

          assert_redirected_to(edit_admin_user_path(@user))
          assert_equal("new@danbooru.donmai.us", @user.reload.email_address.address)
          assert_equal(false, @user.reload.email_address.is_verified?)
          assert_equal(false, @user.user_events.email_change.exists?)

          assert_equal("email_address_update", ModAction.last.category)
          assert_equal(@admin, ModAction.last.creator)
          assert_equal(@user, ModAction.last.subject)
          assert_equal("changed user ##{@user.id}'s email from old@danbooru.donmai.us to new@danbooru.donmai.us", ModAction.last.description)

          assert_enqueued_with(job: MailDeliveryJob, args: ->(args) { args[0..1] == %w[UserMailer email_change_confirmation] })
          perform_enqueued_jobs
          assert_equal([["new@danbooru.donmai.us"], ["old@danbooru.donmai.us"]], ActionMailer::Base.deliveries.map(&:to).sort)
        end

        should "allow adding a new address for a user without an email" do
          @admin = create(:admin_user)
          @user = create(:user)

          assert_difference("EmailAddress.count", 1) do
            put_auth user_email_path(@user), @admin, params: { email_address: { address: "new@danbooru.donmai.us" }}, reauthenticate: true
          end

          assert_redirected_to(edit_admin_user_path(@user))
          assert_equal("new@danbooru.donmai.us", @user.reload.email_address.address)
          assert_equal(false, @user.reload.email_address.is_verified?)
          assert_equal(false, @user.user_events.email_change.exists?)

          assert_equal("email_address_update", ModAction.last.category)
          assert_equal(@admin, ModAction.last.creator)
          assert_equal(@user, ModAction.last.subject)
          assert_equal("changed user ##{@user.id}'s email to new@danbooru.donmai.us", ModAction.last.description)

          assert_enqueued_with(job: MailDeliveryJob, args: ->(args) { args[0..1] == %w[UserMailer email_change_confirmation] })
          perform_enqueued_jobs
          assert_performed_jobs(1, only: MailDeliveryJob)
        end

        should "fail if the email address is invalid" do
          @admin = create(:admin_user)
          @user = create(:user, email_address: build(:email_address, { address: "old@danbooru.donmai.us", is_verified: true }))

          put_auth user_email_path(@user), @admin, params: { email_address: { address: "invalid" }}, reauthenticate: true

          assert_response :success
          assert_equal("old@danbooru.donmai.us", @user.reload.email_address.address)
          assert_equal(true, @user.reload.email_address.is_verified?)
          assert_equal(false, @user.user_events.email_change.exists?)
          assert_equal(false, ModAction.email_address_update.exists?)
          assert_no_enqueued_jobs
        end

        should "fail if the email address is undeliverable" do
          @admin = create(:admin_user)
          @user = create(:user, email_address: build(:email_address, { address: "old@danbooru.donmai.us", is_verified: true }))

          put_auth user_email_path(@user), @admin, params: { email_address: { address: "nobody@invalid.donmai.us" }}, reauthenticate: true

          assert_response :success
          assert_equal("old@danbooru.donmai.us", @user.reload.email_address.address)
          assert_equal(true, @user.reload.email_address.is_verified?)
          assert_equal(false, @user.user_events.email_change.exists?)
          assert_equal(false, ModAction.email_address_update.exists?)
          assert_no_enqueued_jobs
        end

        should "not allow updating a moderator's email address" do
          @admin = create(:admin_user)
          @user = create(:moderator_user, email_address: build(:email_address, { address: "old@danbooru.donmai.us", is_verified: true }))

          put_auth user_email_path(@user), @admin, params: { email_address: { address: "new@danbooru.donmai.us" }}, reauthenticate: true

          assert_response 403
          assert_equal("old@danbooru.donmai.us", @user.reload.email_address.address)
          assert_equal(true, @user.reload.email_address.is_verified?)
          assert_equal(false, @user.user_events.email_change.exists?)
          assert_equal(false, ModAction.email_address_update.exists?)
          assert_no_enqueued_jobs
        end
      end

      context "for a user updating their own email address" do
        should "update an existing address" do
          assert_difference("EmailAddress.count", 0) do
            put_auth user_email_path(@user), @user, params: { email_address: { address: "new@danbooru.donmai.us" }}, reauthenticate: true
          end

          assert_redirected_to(settings_path)
          assert_equal("new@danbooru.donmai.us", @user.reload.email_address.address)
          assert_equal(false, @user.email_address.is_verified)
          assert_equal(true, @user.user_events.email_change.exists?(login_session_id: @user.login_sessions.last.login_id))

          assert_enqueued_with(job: MailDeliveryJob, args: ->(args) { args[0..1] == %w[UserMailer email_change_confirmation] })
          perform_enqueued_jobs
          assert_equal([["bob@ogres.net"], ["new@danbooru.donmai.us"]], ActionMailer::Base.deliveries.map(&:to).sort)
        end

        should "not put the old address in the job's arguments, where admins could see it" do
          put_auth user_email_path(@user), @user, params: { email_address: { address: "new@danbooru.donmai.us" }}, reauthenticate: true

          assert_enqueued_emails 2
          assert_not_includes(enqueued_jobs.pluck("arguments").to_json, "bob@ogres.net")
        end

        should "not email the old address if it bounced" do
          @user.email_address.update!(is_deliverable: false)
          perform_enqueued_jobs(only: MailDeliveryJob) do
            put_auth user_email_path(@user), @user, params: { email_address: { address: "new@danbooru.donmai.us" }}, reauthenticate: true
          end

          assert_equal([["new@danbooru.donmai.us"]], ActionMailer::Base.deliveries.map(&:to))
        end

        should "mark the new address as deliverable when the old one bounced" do
          @user.email_address.update!(is_deliverable: false)
          put_auth user_email_path(@user), @user, params: { email_address: { address: "new@danbooru.donmai.us" }}, reauthenticate: true

          assert_redirected_to(settings_path)
          assert_equal(true, @user.reload.email_address.is_deliverable)
        end

        should "mark a bounced address as deliverable and send a confirmation when the same address is submitted again" do
          @user.email_address.update!(address: "webmaster@danbooru.donmai.us", is_verified: true, is_deliverable: false)
          put_auth user_email_path(@user), @user, params: { email_address: { address: "webmaster@danbooru.donmai.us" }}, reauthenticate: true

          assert_redirected_to(settings_path)
          assert_equal(true, @user.reload.email_address.is_deliverable)
          assert_equal(false, @user.email_address.is_verified)
          assert_enqueued_with(job: MailDeliveryJob, args: ->(args) { args[0..1] == %w[UserMailer email_change_confirmation] })
        end

        should "send a confirmation when a verified address is submitted again" do
          @user.email_address.update!(address: "webmaster@danbooru.donmai.us", is_verified: true)
          put_auth user_email_path(@user), @user, params: { email_address: { address: "webmaster@danbooru.donmai.us" }}, reauthenticate: true

          assert_redirected_to(settings_path)
          assert_equal(false, @user.reload.email_address.is_verified)
          assert_enqueued_with(job: MailDeliveryJob, args: ->(args) { args[0..1] == %w[UserMailer email_change_confirmation] })
        end

        should "create a new address" do
          @user.email_address.destroy

          assert_difference("EmailAddress.count", 1) do
            put_auth user_email_path(@user), @user, params: { email_address: { address: "new@danbooru.donmai.us" }}, reauthenticate: true
          end

          assert_redirected_to(settings_path)
          assert_equal("new@danbooru.donmai.us", @user.reload.email_address.address)
          assert_equal(false, @user.reload.email_address.is_verified)
          assert_equal(true, @user.user_events.email_change.exists?(login_session_id: @user.login_sessions.last.login_id))

          assert_enqueued_with(job: MailDeliveryJob, args: ->(args) { args[0..1] == %w[UserMailer email_change_confirmation] })
          perform_enqueued_jobs
          assert_performed_jobs(1, only: MailDeliveryJob)
        end

        should "allow changing only the capitalization and dots of a Gmail address" do
          user = create(:user, email_address: build(:email_address, address: "foobar@gmail.com", is_verified: true))
          put_auth user_email_path(user), user, params: { email_address: { address: "Foo.Bar@gmail.com" }}, reauthenticate: true

          assert_redirected_to(settings_path)
          assert_equal("Foo.Bar@gmail.com", user.reload.email_address.address)
          assert_equal(false, user.email_address.is_verified)
          assert_enqueued_with(job: MailDeliveryJob, args: ->(args) { args[0..1] == %w[UserMailer email_change_confirmation] })
        end

        should "not allow banned users to change their email address" do
          create(:ban, user: @user, duration: 1.week)
          put_auth user_email_path(@user), @user, params: { email_address: { address: "new@danbooru.donmai.us" }}, reauthenticate: true

          assert_response 403
          assert_equal("bob@ogres.net", @user.reload.email_address.address)
          assert_equal(false, @user.user_events.email_change.exists?)
          assert_no_enqueued_jobs
        end

        should "allow a user to change their email address immediately after verifying it, if it didn't promote them from Restricted" do
          get email_verification_url(@user)

          put_auth user_email_path(@user), @user, params: { email_address: { address: "new@danbooru.donmai.us" }}, reauthenticate: true

          assert_redirected_to(settings_path)
          assert_equal("new@danbooru.donmai.us", @user.reload.email_address.address)
        end

        should "fail if the email address is invalid" do
          put_auth user_email_path(@user), @user, params: { email_address: { address: "invalid" }}, reauthenticate: true

          assert_response :success
          assert_equal("bob@ogres.net", @user.reload.email_address.address)
          assert_equal(false, @user.reload.email_address.is_verified?)
          assert_equal(false, @user.user_events.email_change.exists?)
          assert_equal(false, ModAction.email_address_update.exists?)
          assert_no_enqueued_jobs
        end

        should "fail if the email address is undeliverable" do
          put_auth user_email_path(@user), @user, params: { email_address: { address: "nobody@invalid.donmai.us" }}, reauthenticate: true

          assert_response :success
          assert_equal("bob@ogres.net", @user.reload.email_address.address)
          assert_equal(false, @user.reload.email_address.is_verified?)
          assert_equal(false, @user.user_events.email_change.exists?)
          assert_equal(false, ModAction.email_address_update.exists?)
          assert_no_enqueued_jobs
        end

        should "not count malformed email addresses against the limit on changing your email" do
          Danbooru.config.stubs(:rate_limits_enabled?).returns(true)

          4.times do
            put_auth user_email_path(@user), @user, params: { email_address: { address: "invalid" }}, reauthenticate: true
            assert_response :success
          end

          put_auth user_email_path(@user), @user, params: { email_address: { address: "new@danbooru.donmai.us" }}, reauthenticate: true
          assert_redirected_to(settings_path)
          assert_equal("new@danbooru.donmai.us", @user.reload.email_address.address)
        end

        should "apply the normal rate limit to users without an email address" do
          user = create(:user)
          Danbooru.config.stubs(:rate_limits_enabled?).returns(true)

          responses = 4.times.map do
            user.reload.email_address&.destroy!
            put_auth user_email_path(user), user, params: { email_address: { address: "new@danbooru.donmai.us" }}, reauthenticate: true
            response.status
          end

          assert_equal([302, 302, 302, 429], responses)
        end

        should "rate limit users who repeatedly try an email address that belongs to another user" do
          Danbooru.config.stubs(:rate_limits_enabled?).returns(true)

          responses = 4.times.map do
            put_auth user_email_path(@user), @user, params: { email_address: { address: @other_user.email_address.address }}, reauthenticate: true
            response.status
          end

          assert_equal([200, 200, 200, 429], responses)
        end
      end

      context "for a restricted user" do
        should "not allow changing their email address within 24 hours of being verified" do
          @restricted_user.email_address.update!(address: "test@gmail.com")
          get email_verification_url(@restricted_user)

          put_auth user_email_path(@restricted_user), @restricted_user, params: { email_address: { address: "new@danbooru.donmai.us" }}, reauthenticate: true

          assert_response 403
          assert_equal("test@gmail.com", @restricted_user.reload.email_address.address)
        end

        should "allow changing their email address more than 24 hours after being verified" do
          @restricted_user.email_address.update!(address: "test@gmail.com")
          get email_verification_url(@restricted_user)

          travel_to(25.hours.from_now) do
            put_auth user_email_path(@restricted_user), @restricted_user, params: { email_address: { address: "new@danbooru.donmai.us" }}, reauthenticate: true
          end

          assert_redirected_to(settings_path)
          assert_equal("new@danbooru.donmai.us", @restricted_user.reload.email_address.address)
        end
      end

      should "let admins change other users' email addresses faster than users can change their own" do
        put_auth user_email_path(@user), @user, params: { email_address: { address: "abc@ogres.net" }}, reauthenticate: true
        assert_rate_limit("emails:update", per_minute: 0.1, burst: 3)

        put_auth user_email_path(@user), create(:admin_user), params: { email_address: { address: "xyz@ogres.net" }}, reauthenticate: true
        assert_rate_limit("emails:update", per_minute: 0.2, burst: 5)
      end
    end

    context "#destroy" do
      should "allow a user to remove their own email address" do
        assert_difference("EmailAddress.count", -1) do
          delete_auth user_email_path(@user), @user, reauthenticate: true
        end

        assert_redirected_to(settings_path)
        assert_nil(@user.reload.email_address)
        assert_equal(true, @user.user_events.email_change.exists?)
        perform_enqueued_jobs
        assert_equal([["bob@ogres.net"]], ActionMailer::Base.deliveries.map(&:to))
      end

      should "not allow a user to remove another user's email address" do
        assert_no_difference("EmailAddress.count") do
          delete_auth user_email_path(@user), create(:admin_user), reauthenticate: true
        end

        assert_response 403
      end

      should "allow a user to remove their email address immediately after verifying it, if it didn't promote them from Restricted" do
        get email_verification_url(@user)

        assert_difference("EmailAddress.count", -1) do
          delete_auth user_email_path(@user), @user, reauthenticate: true
        end

        assert_redirected_to(settings_path)
        assert_nil(@user.reload.email_address)
      end

      context "for a restricted user" do
        should "not allow removing their email address within 24 hours of being verified" do
          @restricted_user.email_address.update!(address: "test@gmail.com")
          get email_verification_url(@restricted_user)

          assert_no_difference("EmailAddress.count") do
            delete_auth user_email_path(@restricted_user), @restricted_user, reauthenticate: true
          end

          assert_response 403
          assert_equal(true, @restricted_user.reload.email_address.present?)
        end

        should "allow removing their email address more than 24 hours after being verified" do
          @restricted_user.email_address.update!(address: "test@gmail.com")
          get email_verification_url(@restricted_user)

          travel_to(25.hours.from_now) do
            assert_difference("EmailAddress.count", -1) do
              delete_auth user_email_path(@restricted_user), @restricted_user, reauthenticate: true
            end
          end

          assert_redirected_to(settings_path)
          assert_nil(@restricted_user.reload.email_address)
        end
      end
    end

    context "#verify" do
      context "with a correct verification key" do
        should "mark the email address as verified" do
          assert_equal(false, @user.reload.email_address.is_verified)
          get email_verification_url(@user)

          assert_redirected_to @user
          assert_equal(true, @user.reload.email_address.is_verified)
        end
      end

      should "let approvers without 2FA verify their email address" do
        Danbooru.config.stubs(:require_2fa_for_approvers?).returns(true)
        @user = create(:approver_user)
        login_as(@user)
        @email_address = create(:email_address, user: @user, is_verified: false)

        get verify_user_email_path(@user)
        assert_redirected_to edit_user_totp_path(@user)

        get edit_user_email_path(@user, email_verification_key: @email_address.verification_key)
        assert_redirected_to edit_user_totp_path(@user)

        get verify_user_email_path(@user, email_verification_key: @email_address.verification_key)

        assert_redirected_to @user
        assert_equal(true, @email_address.reload.is_verified?)
      end

      context "with a verification key for a previous email address" do
        should "not mark the new email address as verified" do
          url = email_verification_url(@user)
          @user.email_address.update!(address: "new@danbooru.donmai.us")

          get url

          assert_response 403
          assert_equal(false, @user.reload.email_address.is_verified)
        end
      end

      context "with an expired verification key" do
        should "not mark the email address as verified" do
          url = email_verification_url(@user)

          travel 8.days
          get url

          assert_response 403
          assert_equal(false, @user.reload.email_address.is_verified)
        end
      end

      context "with an incorrect verification key" do
        should "not mark the email address as verified" do
          get verify_user_email_path(@user, email_verification_key: @other_user.email_address.verification_key)

          assert_response 403
          assert_equal(false, @user.reload.email_address.is_verified)
        end
      end

      context "for a Restricted user" do
        context "with a nondisposable email address" do
          should "unrestrict the user's account" do
            @restricted_user.email_address.update!(address: "test@gmail.com")

            get email_verification_url(@restricted_user)

            assert_redirected_to @restricted_user
            assert_equal(true, @restricted_user.reload.email_address.is_verified)
            assert_equal(false, @restricted_user.is_restricted?)
            assert_equal(true, @restricted_user.is_member?)
          end
        end

        context "when self-verification is disabled" do
          should "verify the email but leave the user's account restricted" do
            Danbooru.config.stubs(:self_verification_enabled?).returns(false)
            @restricted_user.email_address.update!(address: "test@gmail.com")

            get email_verification_url(@restricted_user)

            assert_redirected_to @restricted_user
            assert_equal(true, @restricted_user.reload.email_address.is_verified)
            assert_equal(true, @restricted_user.is_restricted?)
            assert_equal(false, @restricted_user.user_events.account_verification.exists?)
          end

          should "tell the user that a moderator has to approve their account" do
            Danbooru.config.stubs(:self_verification_enabled?).returns(false)

            get_auth verify_user_email_path(@restricted_user), @restricted_user

            assert_response :success
            assert_select "#verify-account-notice", count: 0
            assert_select "title", text: /Verify Email/
            assert_select "#a-verify h1", text: "Verify Email"
            assert_select "#a-verify p", text: /until a moderator approves your account/
            assert_select "#a-verify p", text: /you must verify your email address/, count: 0
          end

          should "tell the user that a moderator has to approve their account after they've verified their email" do
            Danbooru.config.stubs(:self_verification_enabled?).returns(false)
            @restricted_user.email_address.update!(is_verified: true)

            get_auth verify_user_email_path(@restricted_user), @restricted_user

            assert_response :success
            assert_select "#a-verify p", text: /is verified/
            assert_select "#a-verify p", text: /until a moderator approves your account/
          end
        end

        context "who verified their email while self-verification was disabled" do
          should "be able to resend the confirmation email to unrestrict their account" do
            @restricted_user.email_address.update!(address: "test@gmail.com", is_verified: true)

            get_auth verify_user_email_path(@restricted_user), @restricted_user
            assert_response :success
            assert_select "#a-verify h1", text: "Verify Account"
            assert_select "form[action=?]", send_confirmation_user_email_path(@restricted_user)

            get email_verification_url(@restricted_user)
            assert_equal(true, @restricted_user.reload.is_member?)
          end
        end

        context "with a verified email address that can't be used to verify their account" do
          should "tell the user to change their email address" do
            @restricted_user.email_address.update!(address: "test@mailinator.com", is_verified: true)

            get_auth verify_user_email_path(@restricted_user), @restricted_user

            assert_response :success
            assert_select "#a-verify p", text: /can't be used to unrestrict your account/
            assert_select "#a-verify a[href=?]", "https://mail.google.com", text: "Gmail"
            assert_select "#a-verify a[href=?]", edit_user_email_path(@restricted_user)
          end
        end

        context "with an old confirmation link" do
          should "link to the verify page in the restricted account notice" do
            old_url = email_verification_url(@restricted_user)
            @restricted_user.email_address.update!(address: "test@gmail.com")

            get_auth old_url, @restricted_user

            assert_response 403
            assert_select "#verify-account-notice a[href=?]", verify_user_email_path(@restricted_user)
          end
        end

        context "with a disposable email address" do
          should "leave the user's account restricted" do
            @restricted_user.email_address.update!(address: "test@mailinator.com")

            get email_verification_url(@restricted_user)

            assert_redirected_to @restricted_user
            assert_equal(true, @restricted_user.reload.email_address.is_verified)
            assert_equal(true, @restricted_user.is_restricted?)
            assert_equal(false, @restricted_user.is_member?)
          end
        end

        should "tell restricted users with a verified address that bounced to change it, not to resend the confirmation" do
          Danbooru.config.stubs(:self_verification_enabled?).returns(true)
          user = create(:restricted_user, email_address: build(:email_address, address: "test@gmail.com", is_verified: true, is_deliverable: false))

          get_auth verify_user_email_path(user), user

          assert_response :success
          assert_select "#a-verify p", text: /can't send email to test@gmail\.com/
          assert_select "#a-verify a[href=?]", edit_user_email_path(user), text: "Change email address"
          assert_select "#a-verify form", count: 0
        end
      end

      context "for a Gold user" do
        should "not change the user's level" do
          @user = create(:gold_user, email_address: build(:email_address, { address: "test@gmail.com", is_verified: false }))
          get email_verification_url(@user)

          assert_redirected_to @user
          assert_equal(true, @user.reload.email_address.is_verified)
          assert_equal(false, @user.is_restricted?)
          assert_equal(true, @user.is_gold?)
        end
      end

      context "for a user without an email address" do
        should "redirect to the add email page" do
          @user.email_address.destroy!
          get_auth verify_user_email_path(@user), @user
          assert_redirected_to edit_user_email_path(@user)
        end
      end

      context "for a user with an unverified email address" do
        should "say the confirmation email was already sent and offer to resend it" do
          get_auth verify_user_email_path(@user), @user
          assert_response :success
          assert_select "#a-verify", text: /We sent a confirmation email to bob@ogres\.net/
          assert_select "input.button-primary[type=submit][value=?]", "Resend confirmation email"
        end
      end

      context "for a user with a verified email address" do
        should "say the email address is already verified" do
          @user.email_address.update!(is_verified: true)
          get_auth verify_user_email_path(@user), @user

          assert_response :success
          assert_select "#a-verify", text: /bob@ogres\.net is verified/
          assert_select "input[type=submit]", count: 0
        end
      end

      context "for a user with an undeliverable email address" do
        should "ask the user to change their email address" do
          @user.email_address.update!(is_deliverable: false)
          get_auth verify_user_email_path(@user), @user

          assert_response :success
          assert_select "#a-verify", text: /can't send email to bob@ogres\.net/
          assert_select "#a-verify a[href=?]", edit_user_email_path(@user)
          assert_select "input[type=submit]", count: 0
        end

        should "not ask banned users to change their email address" do
          create(:ban, user: @user)
          @user.email_address.update!(is_deliverable: false)
          get_auth verify_user_email_path(@user), @user

          assert_response :success
          assert_select "#a-verify", text: /can't send email to bob@ogres\.net/
          assert_select "#a-verify a[href=?]", edit_user_email_path(@user), count: 0
        end
      end

      context "for an unauthorized user" do
        should "fail" do
          get_auth verify_user_email_path(@user), @other_user
          assert_response 403
        end

        should "return 403 for an anonymous user whether or not the user has an email address" do
          get verify_user_email_path(@user)
          assert_response 403

          @user.email_address.destroy!
          get verify_user_email_path(@user)
          assert_response 403
        end

        should "return 403 for another user when the target user has no email address" do
          @user.email_address.destroy!
          get_auth verify_user_email_path(@user), @other_user
          assert_response 403
        end

        should "return 403 with an invalid or mismatched verification key when the target user has no email address" do
          @user.email_address.destroy!

          get verify_user_email_path(@user, email_verification_key: "invalid")
          assert_response 403

          get verify_user_email_path(@user, email_verification_key: @other_user.email_address.verification_key)
          assert_response 403

          get verify_user_email_path(@user), params: { email_verification_key: ["invalid"] }
          assert_response 403
        end
      end
    end

    context "#send_confirmation" do
      context "for an authorized user" do
        should "resend the confirmation email" do
          post_auth send_confirmation_user_email_path(@user), @user

          assert_redirected_to @user
          assert_enqueued_emails 1
        end

        should "send the confirmation email to a deliverable address" do
          perform_enqueued_jobs(only: MailDeliveryJob) do
            post_auth send_confirmation_user_email_path(@user), @user
          end

          assert_equal(1, ActionMailer::Base.deliveries.size)
          assert_match(/Confirmation email sent/, flash[:notice])
        end

        should "be rate limited" do
          login_as(@user)
          Danbooru.config.stubs(:rate_limits_enabled?).returns(true)

          responses = 4.times.map do
            post send_confirmation_user_email_path(@user)
            response.status
          end

          assert_equal([302, 302, 302, 429], responses)
          assert_enqueued_emails 3
        end

        should "not fail if the user doesn't have an email address" do
          @user = create(:user)
          post_auth send_confirmation_user_email_path(@user), @user

          assert_response 403
          assert_no_enqueued_emails
        end
      end

      context "for an unauthorized user" do
        should "fail" do
          post_auth send_confirmation_user_email_path(@user), @other_user

          assert_response 403
          assert_no_enqueued_emails
        end
      end
    end
  end
end
