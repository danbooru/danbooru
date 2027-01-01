require "test_helper"

class SessionsControllerTest < ActionDispatch::IntegrationTest
  # Start a session and return the token the 2FA page would give the user after they entered their password.
  def verify_totp_token(user)
    get login_path
    user.signed_id(purpose: "verify_totp/#{session[:session_id]}", expires_in: 10.minutes)
  end

  def login(name, password, ip)
    reset! # clear session id
    post session_path, params: { session: { name:, password: }}, headers: { REMOTE_ADDR: ip }
  end

  def api_key_headers(user)
    { Authorization: ActionController::HttpAuthentication::Basic.encode_credentials(user.name, create(:api_key, user: user).key) }
  end

  def csrf_token
    css_select("meta[name='csrf-token']").first["content"]
  end

  context "the sessions controller" do
    setup do
      @user = create(:user, password: "password", email_address_attributes: { address: "Foo.Bar+nospam@Googlemail.com" })
    end

    context "new action" do
      should "render if the user is not logged in" do
        get new_session_path

        assert_response :success
        assert_select "input[name='session[name]']"
        assert_select "input[type=password][name='session[password]']"
      end

      should "not pass javascript: URLs to the login form" do
        get new_session_path(url: "javascript://www.example.com/%0Aalert(1)")

        assert_response :success
        assert_select "input[name='session[url]'][value='#{root_path}']"
      end

      should "fail if the user is already logged in" do
        get_auth new_session_path, @user
        assert_response 403
      end
    end

    context "new action with malformed params" do
      should "return 400 for a session param that isn't a hash" do
        get new_session_path, params: { session: ["x"] }
        assert_response 400
      end
    end

    context "create action" do
      should "fail if the user is already logged in" do
        post_auth session_path, @user, params: { session: { name: @user.name, password: "password" }}

        assert_response 403
      end

      should "log the user in when given the correct password" do
        freeze_time
        post session_path, params: { session: { name: @user.name, password: "password" }}

        assert_redirected_to root_path
        assert_equal(@user.id, session[:user_id])
        assert_equal(@user.login_sessions.last.login_id, session[:login_id])
        assert_nil(session[:last_authenticated_at])
        assert_equal(Time.now.utc.inspect, @user.reload.last_logged_in_at.utc.inspect)
        assert_equal("127.0.0.1", @user.last_ip_addr.to_s)
        assert_equal(true, @user.user_events.login.exists?(login_session_id: session[:login_id]))
      end

      should "not keep a password confirmation from before the login" do
        UserLoginPolicy.any_instance.stubs(:reauthenticate?).returns(true)
        post reauthenticate_session_path(format: :json), params: { session: { password: "password" }}, headers: api_key_headers(@user)
        assert_not_nil(session[:last_authenticated_at])

        user = create(:user)
        post session_path, params: { session: { name: user.name, password: user.password }}

        assert_equal(user.id, session[:user_id])
        assert_nil(session[:last_authenticated_at])
      end

      should "log the user in when given their email address" do
        freeze_time
        post session_path, params: { session: { name: "Foo.Bar+nospam@Googlemail.com", password: "password" }}

        assert_redirected_to root_path
        assert_equal(@user.id, session[:user_id])
        assert_equal(@user.login_sessions.last.login_id, session[:login_id])
        assert_nil(session[:last_authenticated_at])
        assert_equal(Time.now.utc.inspect, @user.reload.last_logged_in_at.utc.inspect)
        assert_equal("127.0.0.1", @user.last_ip_addr.to_s)
        assert_equal(true, @user.user_events.login.exists?(login_session_id: session[:login_id]))
      end

      should "normalize the user's email address when logging in" do
        freeze_time
        post session_path, params: { session: { name: "foobar@gmail.com", password: "password" }}

        assert_redirected_to root_path
        assert_equal(@user.id, session[:user_id])
        assert_equal(@user.login_sessions.last.login_id, session[:login_id])
        assert_nil(session[:last_authenticated_at])
        assert_equal(Time.now.utc.inspect, @user.reload.last_logged_in_at.utc.inspect)
        assert_equal("127.0.0.1", @user.last_ip_addr.to_s)
        assert_equal(true, @user.user_events.login.exists?(login_session_id: session[:login_id]))
      end

      should "be case-insensitive towards the user's name when logging in" do
        freeze_time
        post session_path, params: { session: { name: @user.name.upcase, password: "password" }}

        assert_redirected_to root_path
        assert_equal(@user.id, session[:user_id])
        assert_equal(@user.login_sessions.last.login_id, session[:login_id])
        assert_nil(session[:last_authenticated_at])
        assert_equal(Time.now.utc.inspect, @user.reload.last_logged_in_at.utc.inspect)
        assert_equal("127.0.0.1", @user.last_ip_addr.to_s)
        assert_equal(true, @user.user_events.login.exists?(login_session_id: session[:login_id]))
      end

      should "ignore spaces around the username" do
        user = create(:user)
        post session_path, params: { session: { name: " #{user.name} ", password: user.password }}

        assert_redirected_to root_path
        assert_equal(user.id, session[:user_id])
      end

      should "work when logging in with a numeric name" do
        user = create(:user, name: "123456789", password: "987654321")
        post session_path(format: :html), params: { session: { name: 123_456_789, password: 987_654_321 }}, as: :json

        assert_redirected_to root_path
        assert_equal(user.id, session[:user_id])
      end

      should "not log the user in when given an incorrect username + password combination" do
        post session_path, params: { session: { name: @user.name, password: "wrong" }}

        assert_response 401
        assert_nil(session[:user_id])
        assert_nil(session[:login_id])
        assert_nil(session[:last_authenticated_at])
        assert_equal(true, @user.user_events.failed_login.exists?(login_session_id: nil))
      end

      should "hash the password even when given an unregistered email" do
        BCrypt::Password.expects(:create).once
        post session_path, params: { session: { name: "foo@gmail.com", password: "" }}

        assert_response 401
        assert_nil(session[:user_id])
        assert_nil(session[:login_id])
        assert_nil(session[:last_authenticated_at])
      end

      should "hash the password even when given a nonexistent username" do
        BCrypt::Password.expects(:create).once
        post session_path, params: { session: { name: "dne", password: "" }}

        assert_response 401
        assert_nil(session[:user_id])
        assert_nil(session[:login_id])
        assert_nil(session[:last_authenticated_at])
      end

      should "look up the IP even when given an unregistered email" do
        Danbooru.config.stubs(:ip_intelligence_provider).returns("ipregistry://ipregistry-key")
        stub_request(:get, "https://api.ipregistry.co/45.83.91.1").to_return_json(body: { connection: { type: "isp" }, security: { is_vpn: false }})

        post session_path, params: { session: { name: "foo@gmail.com", password: "password" }}, headers: { REMOTE_ADDR: "45.83.91.1" }

        assert_response 401
        assert_equal(true, IpGeolocation.exists?(ip_addr: "45.83.91.1"))
      end

      should "not log the user in when given an incorrect email" do
        post session_path, params: { session: { name: "foo@gmail.com", password: "password" }}

        assert_response 401
        assert_nil(session[:user_id])
        assert_nil(session[:login_id])
        assert_nil(session[:last_authenticated_at])
      end

      should "not log the user in when given an incorrect username" do
        post session_path, params: { session: { name: "dne", password: "password" }}

        assert_response 401
        assert_nil(session[:user_id])
        assert_nil(session[:login_id])
        assert_nil(session[:last_authenticated_at])
      end

      should "fail like a wrong password when the name and password aren't strings" do
        user = create(:user)

        post session_path, params: { session: { name: [user.name], password: { a: user.password }}}
        assert_response 401
        assert_match(/Incorrect username or password/, response.body)
        assert_nil(session[:user_id])

        post session_path, params: { session: { name: { a: user.name }, password: [user.password] }}
        assert_response 401
        assert_match(/Incorrect username or password/, response.body)
        assert_nil(session[:user_id])

        post session_path, params: { session: { name: user.name, password: [user.password] }}
        assert_response 401
        assert_match(/Incorrect username or password/, response.body)
        assert_nil(session[:user_id])

        post session_path, params: { session: { name: user.name, password: { a: user.password }}}
        assert_response 401
        assert_match(/Incorrect username or password/, response.body)
        assert_nil(session[:user_id])
      end

      should "fail like a wrong password when there's no session param" do
        post session_path

        assert_response 401
        assert_match(/Incorrect username or password/, response.body)
        assert_nil(session[:user_id])
      end

      should "not allow approvers without 2FA to login from a proxy" do
        user = create(:approver_user, password: "password")
        Danbooru::IpAddress.any_instance.stubs(:is_proxy?).returns(true)

        post session_path, params: { session: { name: user.name, password: "password" }}

        assert_response 401
        assert_nil(session[:user_id])
        assert_nil(session[:login_id])
        assert_nil(session[:last_authenticated_at])
      end

      should "not allow inactive accounts without 2FA to login from a proxy" do
        user = create(:user, password: "password", last_logged_in_at: 7.months.ago)
        Danbooru::IpAddress.any_instance.stubs(:is_proxy?).returns(true)

        post session_path, params: { session: { name: user.name, password: "password" }}

        assert_response 401
        assert_nil(session[:user_id])
        assert_nil(session[:login_id])
        assert_nil(session[:last_authenticated_at])
      end

      should "allow active accounts without 2FA to login from a proxy" do
        user = create(:user, password: "password", last_logged_in_at: 5.months.ago)
        Danbooru::IpAddress.any_instance.stubs(:is_proxy?).returns(true)

        post session_path, params: { session: { name: user.name, password: "password" }}

        assert_equal(user.id, session[:user_id])
      end

      should "treat accounts with no last login time as inactive" do
        user = create(:user, password: "password")
        user.update!(last_logged_in_at: nil)

        Danbooru::IpAddress.any_instance.stubs(:is_proxy?).returns(true)
        post session_path, params: { session: { name: user.name, password: "password" }}
        assert_response 401
        assert_nil(session[:user_id])

        Danbooru::IpAddress.any_instance.stubs(:is_proxy?).returns(false)
        post session_path, params: { session: { name: user.name, password: "password" }}
        assert_equal(user.id, session[:user_id])
      end

      should "allow approvers with 2FA enabled to login from a proxy" do
        user = create(:user_with_2fa, password: "password", level: User::Levels::APPROVER)
        Danbooru::IpAddress.any_instance.stubs(:is_proxy?).returns(true)

        post session_path, params: { session: { name: user.name, password: "password" }}

        assert_response :success
        assert_nil(session[:user_id])
        assert_nil(session[:login_id])
        assert_nil(session[:last_authenticated_at])
        assert_equal(false, user.login_sessions.exists?)
        assert_equal(true, user.user_events.totp_login_pending_verification.exists?(login_session_id: nil))
      end

      should "not log the user in yet if they have 2FA enabled" do
        user = create(:user_with_2fa, password: "password")

        post session_path, params: { session: { name: user.name, password: "password" }}

        assert_response :success
        assert_nil(session[:user_id])
        assert_nil(session[:login_id])
        assert_nil(session[:last_authenticated_at])
        assert_equal(false, user.login_sessions.exists?)
        assert_equal(true, user.user_events.totp_login_pending_verification.exists?(login_session_id: nil))
      end

      should "not include form params in the canonical URL" do
        user = create(:user_with_2fa, password: "password")

        post session_path, params: { session: { name: user.name, password: "password" }}
        assert_response :success
        assert_select "link[rel=canonical][href=?]", session_url
      end

      should "not log the user in if the captcha is invalid" do
        # https://developers.cloudflare.com/turnstile/reference/testing/#dummy-sitekeys-and-secret-keys
        Danbooru.config.stubs(:captcha_site_key).returns("3x00000000000000000000FF") # forces an interactive challenge
        Danbooru.config.stubs(:captcha_secret_key).returns("2x0000000000000000000000000000000AA") # always fails

        post session_path, params: { "session": { name: @user.name, password: "password" }, "cf-turnstile-response": "blah" }

        assert_response 401
        assert_nil(session[:user_id])
        assert_nil(session[:login_id])
        assert_nil(session[:last_authenticated_at])
        assert_equal(false, @user.login_sessions.exists?)
        assert_equal(false, @user.user_events.failed_login.exists?(login_session_id: nil))
      end

      should "log the user in if the captcha is valid" do
        Danbooru.config.stubs(:captcha_site_key).returns("3x00000000000000000000FF") # forces an interactive challenge
        Danbooru.config.stubs(:captcha_secret_key).returns("1x0000000000000000000000000000000AA") # always passes

        freeze_time
        post session_path, params: { "session": { name: @user.name, password: "password", url: users_path }, "cf-turnstile-response": "blah" }

        assert_redirected_to users_path
        assert_equal(@user.id, session[:user_id])
        assert_equal(@user.login_sessions.last.login_id, session[:login_id])
        assert_nil(session[:last_authenticated_at])
        assert_equal(Time.now.utc.inspect, @user.reload.last_logged_in_at.utc.inspect)
        assert_equal("127.0.0.1", @user.last_ip_addr.to_s)
        assert_equal(true, @user.user_events.login.exists?(login_session_id: session[:login_id]))
      end

      should "redirect the user when given an url param" do
        post session_path, params: { session: { name: @user.name, password: "password" }, url: tags_path }
        assert_redirected_to tags_path
      end

      should "not allow redirects to protocol-relative URLs" do
        post session_path, params: { session: { name: @user.name, password: "password" }, url: "//example.com" }
        assert_redirected_to root_path
      end

      should "not allow redirects to javascript: URLs" do
        post session_path, params: { session: { name: @user.name, password: "password", url: "javascript://www.example.com/%0Aalert(1)" }}
        assert_redirected_to root_path
      end

      should "not allow redirects to URLs with a tab after the first slash" do
        post session_path, params: { session: { name: @user.name, password: "password" }, url: "/\t/example.com" }
        assert_redirected_to root_path
      end

      should "not allow redirects to URLs with a newline after the first slash" do
        post session_path, params: { session: { name: @user.name, password: "password" }, url: "/\n/example.com" }
        assert_redirected_to root_path
      end

      should "not allow deleted users to login" do
        @user.update!(is_deleted: true)
        BCrypt::Password.any_instance.expects(:==).once.returns(true)
        post session_path, params: { session: { name: @user.name, password: "password" }}

        assert_response 401
        assert_nil(session[:user_id])
        assert_nil(session[:login_id])
        assert_nil(session[:last_authenticated_at])
        assert_equal(false, @user.login_sessions.exists?)
        assert_equal(true, @user.user_events.failed_login.exists?(login_session_id: nil))
      end

      should "not allow the system user to login" do
        Danbooru.config.stubs(:system_user).returns(@user.name)
        post session_path, params: { session: { name: @user.name, password: "password" }}

        assert_response 401
        assert_nil(session[:user_id])
        assert_equal(false, @user.login_sessions.exists?)
      end

      should "not allow IP banned users to login" do
        @ip_ban = create(:ip_ban, category: :full, ip_addr: "1.2.3.4")
        post session_path, params: { session: { name: @user.name, password: "password" }}, headers: { REMOTE_ADDR: "1.2.3.4" }

        assert_response 403
        assert_nil(session[:user_id])
        assert_nil(session[:login_id])
        assert_nil(session[:last_authenticated_at])
        assert_equal(false, @user.login_sessions.exists?)
        assert_equal(false, @user.user_events.failed_login.exists?(login_session_id: nil)) # XXX request is blocked before we get to the login process

        assert_equal(1, @ip_ban.reload.hit_count)
        assert(@ip_ban.last_hit_at > 1.minute.ago)
      end

      should "allow IP banned moderators to login" do
        @ip_ban = create(:ip_ban, category: :full, ip_addr: "1.2.3.4")
        @mod = create(:moderator_user, password: "password")
        post session_path, params: { session: { name: @mod.name, password: "password" }}, headers: { REMOTE_ADDR: "1.2.3.4" }

        assert_redirected_to root_path
        assert_equal(@mod.id, session[:user_id])
        assert_equal(0, @ip_ban.reload.hit_count)
      end

      should "not allow IP banned moderators to login with an incorrect password" do
        @ip_ban = create(:ip_ban, category: :full, ip_addr: "1.2.3.4")
        @mod = create(:moderator_user, :with_email, password: "password")
        post session_path, params: { session: { name: @mod.email_address.address, password: "wrong" }}, headers: { REMOTE_ADDR: "1.2.3.4" }

        assert_response 403
        assert_nil(session[:user_id])
        assert_equal(false, @mod.user_events.failed_login.exists?)
      end

      should "not allow IP banned users to login with an incorrect password" do
        @ip_ban = create(:ip_ban, category: :full, ip_addr: "1.2.3.4")
        post session_path, params: { session: { name: @user.name, password: "wrong" }}, headers: { REMOTE_ADDR: "1.2.3.4" }

        assert_response 403
        assert_equal(false, @user.user_events.failed_login.exists?)
      end

      should "allow partial IP banned users to login" do
        @ip_ban = create(:ip_ban, category: :partial, ip_addr: "1.2.3.4")
        post session_path, params: { session: { name: @user.name, password: "password" }}, headers: { REMOTE_ADDR: "1.2.3.4" }

        assert_redirected_to root_path
        assert_equal(@user.id, session[:user_id])
        assert_equal(@user.login_sessions.last.login_id, session[:login_id])
        assert_equal(0, @ip_ban.reload.hit_count)
        assert_nil(@ip_ban.last_hit_at)
      end

      should "ignore deleted IP bans when logging in" do
        @ip_ban = create(:ip_ban, is_deleted: true, category: :full, ip_addr: "1.2.3.4")
        post session_path, params: { session: { name: @user.name, password: "password" }}, headers: { REMOTE_ADDR: "1.2.3.4" }

        assert_redirected_to root_path
        assert_equal(@user.id, session[:user_id])
        assert_equal(@user.login_sessions.last.login_id, session[:login_id])
        assert_equal(0, @ip_ban.reload.hit_count)
        assert_nil(@ip_ban.last_hit_at)
      end

      should "return to the same search and page the user was on after using the navbar's Login link" do
        user = create(:user)
        get "/posts?tags=1girl+100%25&page=2"
        assert_response :success

        get css_select("#nav-login").sole["href"]
        post session_path, params: { session: { name: user.name, password: user.password, url: css_select("#session_url").sole["value"] }}

        assert_equal(user.id, session[:user_id])
        assert_redirected_to "/posts?tags=1girl+100%25&page=2"
      end

      should "return to the page with its params after logging in" do
        user = create(:user, password: "password")
        url = "/uploads/new?url=https%3A%2F%2Fexample.com%2Fa%3Fb%3D1%26c%3D2"

        get url
        assert_response 403

        get css_select("a").find { |link| link.text == "logging in" }["href"]
        assert_response :success

        post session_path, params: { session: { name: user.name, password: "password", url: css_select("input[name='session[url]']").first["value"] }}
        assert_redirected_to url
      end

      context "for a builder" do
        context "with 2FA and with an email address" do
          should "not send a login verification email when logging in from a new IP address" do
            user = create(:user_with_2fa, level: User::Levels::BUILDER, password: "password", email_address_attributes: { address: "user@example.com" })

            post session_path, params: { session: { name: user.name, password: "password" }}, headers: { REMOTE_ADDR: "1.2.3.4" }

            assert_response :success
            assert_nil(session[:user_id])
            assert_nil(session[:login_id])
            assert_nil(session[:last_authenticated_at])
            assert_equal(false, user.login_sessions.exists?)
            assert_equal(true, user.user_events.totp_login_pending_verification.exists?(login_session_id: nil))
            assert_no_enqueued_jobs
          end
        end

        context "without 2FA but with an email address" do
          should "send a login verification email when logging in from a new IP address" do
            user = create(:builder_user, password: "password", email_address_attributes: { address: "user@example.com" })

            post session_path, params: { session: { name: user.name, password: "password" }}, headers: { REMOTE_ADDR: "1.2.3.4" }

            assert_response 401
            assert_nil(session[:user_id])
            assert_nil(session[:login_id])
            assert_nil(session[:last_authenticated_at])
            assert_equal(false, user.login_sessions.exists?)
            assert_equal(true, user.user_events.login_pending_verification.exists?(login_session_id: nil))

            assert_enqueued_with(job: MailDeliveryJob, args: ->(args) { args[0..1] == %w[UserMailer login_verification] })
            perform_enqueued_jobs
            assert_performed_jobs(1, only: MailDeliveryJob)
          end

          should "not send a login verification email when logging in from an authorized IP address" do
            user = create(:builder_user, password: "password", email_address_attributes: { address: "user@example.com" })
            create(:user_event, user: user, category: :login_location_verified, ip_addr: "1.2.3.4")

            freeze_time
            post session_path, params: { session: { name: user.name, password: "password" }}, headers: { REMOTE_ADDR: "1.2.3.4" }

            assert_redirected_to root_path
            assert_equal(user.id, session[:user_id])
            assert_equal(user.login_sessions.last.login_id, session[:login_id])
            assert_nil(session[:last_authenticated_at])
            assert_equal(Time.now.utc.inspect, user.reload.last_logged_in_at.utc.inspect)
            assert_equal("1.2.3.4", user.reload.last_ip_addr.to_s)
            assert_equal(true, user.user_events.login.exists?(login_session_id: session[:login_id]))
            assert_no_enqueued_jobs
          end

          should "accept a verified login if the user's IP address changes before they log in again" do
            user = create(:builder_user, password: "password", email_address_attributes: { address: "user@example.com" })

            get login_path, headers: { REMOTE_ADDR: "1.2.3.4" }
            post session_path, params: { session: { name: user.name, password: "password" }}, headers: { REMOTE_ADDR: "1.2.3.4" }
            assert_response 401

            signed_login_event = user.user_events.login_pending_verification.last.generate_token_for(:login_verification)
            open_session.post login_verification_path, params: { signed_login_event: signed_login_event }
            post session_path, params: { session: { name: user.name, password: "password" }}, headers: { REMOTE_ADDR: "5.6.7.8" }

            assert_redirected_to root_path
            assert_equal(user.id, session[:user_id])
          end

          should "not count failed login attempts as authorized IPs" do
            user = create(:builder_user, password: "password", email_address_attributes: { address: "user@example.com" })
            create(:user_event, user: user, category: :failed_login, ip_addr: "1.2.3.4")

            post session_path, params: { session: { name: user.name, password: "password" }}, headers: { REMOTE_ADDR: "1.2.3.4" }

            assert_response 401
            assert_nil(session[:user_id])
            assert_nil(session[:login_id])
            assert_nil(session[:last_authenticated_at])
            assert_equal(true, user.user_events.login_pending_verification.exists?(login_session_id: nil))

            assert_enqueued_with(job: MailDeliveryJob, args: ->(args) { args[0..1] == %w[UserMailer login_verification] })
            perform_enqueued_jobs
            assert_performed_jobs(1, only: MailDeliveryJob)
          end
        end

        context "without 2FA and with an undeliverable email address" do
          should "deny logins from a new IP address" do
            user = create(:builder_user, password: "password", email_address_attributes: { address: "user@example.com", is_deliverable: false })

            post session_path, params: { session: { name: user.name, password: "password" }}, headers: { REMOTE_ADDR: "1.2.3.4" }

            assert_response 401
            assert_match(/your email address can't receive mail/, response.body)
            assert_nil(session[:user_id])
            assert_equal(false, user.login_sessions.exists?)
            assert_equal(true, user.user_events.failed_login.exists?)
            assert_equal(false, user.user_events.login_pending_verification.exists?)
            assert_no_enqueued_jobs
          end

          should "allow logins from an authorized IP address" do
            user = create(:builder_user, password: "password", email_address_attributes: { address: "user@example.com", is_deliverable: false })
            create(:user_event, user: user, category: :login_location_verified, ip_addr: "1.2.3.4")

            post session_path, params: { session: { name: user.name, password: "password" }}, headers: { REMOTE_ADDR: "1.2.3.4" }

            assert_redirected_to root_path
            assert_equal(user.id, session[:user_id])
            assert_no_enqueued_jobs
          end
        end

        context "without 2FA or an email address" do
          should "not send a login verification email when logging in from a new IP address" do
            user = create(:builder_user, password: "password")

            freeze_time
            post session_path, params: { session: { name: user.name, password: "password" }}, headers: { REMOTE_ADDR: "1.2.3.4" }

            assert_redirected_to root_path
            assert_equal(user.id, session[:user_id])
            assert_equal(user.login_sessions.last.login_id, session[:login_id])
            assert_nil(session[:last_authenticated_at])
            assert_equal(Time.now.utc.inspect, user.reload.last_logged_in_at.utc.inspect)
            assert_equal("1.2.3.4", user.reload.last_ip_addr.to_s)
            assert_equal(true, user.user_events.login.exists?(login_session_id: session[:login_id]))
            assert_no_enqueued_jobs
          end
        end
      end

      context "for an approver without 2FA when 2FA is required" do
        setup do
          Danbooru.config.stubs(:require_2fa_for_approvers?).returns(true)
          Danbooru.config.stubs(:mail_delivery_url).returns("smtp://localhost")
          @approver = create(:approver_user, password: "password", email_address_attributes: { address: "user@example.com" })
          create(:user_event, user: @approver, category: :login, ip_addr: "1.2.3.4", created_at: 1.day.ago)
          @login_params = { session: { name: @approver.name, password: "password" }}
        end

        should "require every login to be verified by email, even from an authorized IP address" do
          get login_path, headers: { REMOTE_ADDR: "1.2.3.4" }
          post session_path, params: @login_params, headers: { REMOTE_ADDR: "1.2.3.4" }

          assert_response 401
          assert_match(/Check your email to verify this login/, response.body)
          assert_nil(session[:user_id])
          assert_enqueued_with(job: MailDeliveryJob, args: ->(args) { args[0..1] == %w[UserMailer login_verification] })

          signed_login_event = @approver.user_events.login_pending_verification.last.generate_token_for(:login_verification)
          open_session.post login_verification_path, params: { signed_login_event: signed_login_event }
          post session_path, params: @login_params, headers: { REMOTE_ADDR: "1.2.3.4" }

          assert_redirected_to root_path
          assert_equal(@approver.id, session[:user_id])

          follow_redirect!
          assert_redirected_to edit_user_totp_path(@approver)
        end

        should "not accept a login verified in another browser" do
          get login_path, headers: { REMOTE_ADDR: "1.2.3.4" }
          create(:user_event, user: @approver, category: :login_location_verified, ip_addr: "1.2.3.4")
          post session_path, params: @login_params, headers: { REMOTE_ADDR: "1.2.3.4" }
          assert_response 401
          assert_nil(session[:user_id])
        end

        should "not accept a login verified for another account in the same browser" do
          other_approver = create(:approver_user, :with_email)

          get login_path
          post session_path, params: { session: { name: @approver.name, password: "password" }}
          assert_response 401
          signed_login_event = @approver.user_events.login_pending_verification.last.generate_token_for(:login_verification)
          open_session.post login_verification_path, params: { signed_login_event: signed_login_event }

          post session_path, params: { session: { name: other_approver.name, password: "password" }}
          assert_response 401
          assert_match(/Check your email to verify this login/, response.body)
          assert_nil(session[:user_id])

          post session_path, params: { session: { name: @approver.name, password: "password" }}
          assert_redirected_to root_path
          assert_equal(@approver.id, session[:user_id])
        end

        should "not accept the same verified login twice" do
          get login_path, headers: { REMOTE_ADDR: "1.2.3.4" }
          post session_path, params: @login_params, headers: { REMOTE_ADDR: "1.2.3.4" }

          signed_login_event = @approver.user_events.login_pending_verification.last.generate_token_for(:login_verification)
          open_session.post login_verification_path, params: { signed_login_event: signed_login_event }
          post session_path, params: @login_params, headers: { REMOTE_ADDR: "1.2.3.4" }
          assert_equal(@approver.id, session[:user_id])

          delete session_path, headers: { REMOTE_ADDR: "1.2.3.4" }
          post session_path, params: @login_params, headers: { REMOTE_ADDR: "1.2.3.4" }

          assert_response 401
          assert_match(/Check your email to verify this login/, response.body)
          assert_nil(session[:user_id])
        end

        should "not accept a login verified too long ago" do
          get login_path, headers: { REMOTE_ADDR: "1.2.3.4" }
          post session_path, params: @login_params, headers: { REMOTE_ADDR: "1.2.3.4" }
          create(:user_event, user: @approver, category: :login_location_verified, ip_addr: "1.2.3.4", session_id: session[:session_id], created_at: 1.hour.ago)
          post session_path, params: @login_params, headers: { REMOTE_ADDR: "1.2.3.4" }
          assert_response 401
          assert_nil(session[:user_id])
        end

        should "deny logins if the user doesn't have an email address, even from an authorized IP address" do
          @approver.email_address.destroy!

          post session_path, params: @login_params, headers: { REMOTE_ADDR: "1.2.3.4" }

          assert_response 401
          assert_match(/Your account needs a working email address/, response.body)
          assert_nil(session[:user_id])
          assert_equal(true, @approver.user_events.failed_login.exists?)
          assert_no_enqueued_jobs
        end

        should "deny logins if the user's email address is undeliverable, even from an authorized IP address" do
          @approver.email_address.update!(is_deliverable: false)

          post session_path, params: @login_params, headers: { REMOTE_ADDR: "1.2.3.4" }

          assert_response 401
          assert_match(/Your account needs a working email address/, response.body)
          assert_nil(session[:user_id])
          assert_no_enqueued_jobs
        end

        should "allow logins without an email address if the site can't send email" do
          Danbooru.config.stubs(:mail_delivery_url).returns(nil)
          @approver.email_address.destroy!

          post session_path, params: @login_params, headers: { REMOTE_ADDR: "5.6.7.8" }

          assert_redirected_to root_path
          assert_equal(@approver.id, session[:user_id])
        end

        should "allow logins from an authorized IP address if the site can't send email" do
          Danbooru.config.stubs(:mail_delivery_url).returns(nil)

          post session_path, params: @login_params, headers: { REMOTE_ADDR: "1.2.3.4" }

          assert_redirected_to root_path
          assert_equal(@approver.id, session[:user_id])
        end
      end

      context "for a user whose password was in a data breach" do
        setup do
          Danbooru.config.stubs(:pwned_passwords_enabled?).returns(true)
          Danbooru.config.stubs(:mail_delivery_url).returns("smtp://localhost")
        end

        should "send a login verification email when logging in from a new IP address" do
          login(@user.name, "password", "1.2.3.4")

          assert_response 401
          assert_select ".notice-error", text: "Check your email to verify this login, then come back here and log in again"
          assert_nil(session[:user_id])
          assert_equal(false, @user.login_sessions.exists?)
          assert_equal(true, @user.user_events.login_pending_verification.exists?)
          assert_enqueued_with(job: MailDeliveryJob, args: ->(args) { args[0..1] == %w[UserMailer login_verification] })
        end

        should "allow logins from a new IP address if the user doesn't have an email address, and ask them to change their password" do
          user = create(:user, password: "password", allow_insecure_password: true)
          login(user.name, "password", "1.2.3.4")

          assert_redirected_to root_path
          assert_equal(user.id, session[:user_id])
          assert_no_enqueued_jobs

          get user_path(user)
          assert_select ".insecure-password-notice"
        end

        should "allow logins from a new IP address if the user's email address is undeliverable" do
          user = create(:user, password: "password", allow_insecure_password: true, email_address_attributes: { address: "user@example.com", is_deliverable: false })
          login(user.name, "password", "1.2.3.4")

          assert_redirected_to root_path
          assert_equal(user.id, session[:user_id])
          assert_no_enqueued_jobs
        end

        should "allow logins from an authorized IP address, and ask the user to change their password" do
          user = create(:user, password: "password", allow_insecure_password: true)
          create(:user_event, user: user, category: :login, ip_addr: "1.2.3.4")
          login(user.name, "password", "1.2.3.4")

          assert_redirected_to root_path
          assert_equal(user.id, session[:user_id])

          get user_path(user)
          assert_select ".insecure-password-notice"
        end

        should "allow logins from a new IP address after the user verifies the login" do
          login(@user.name, "password", "1.2.3.4")
          signed_login_event = @user.user_events.login_pending_verification.last.generate_token_for(:login_verification)
          post login_verification_path, params: { signed_login_event: signed_login_event }
          login(@user.name, "password", "1.2.3.4")

          assert_redirected_to root_path
          assert_equal(@user.id, session[:user_id])
        end

        should "allow logins after the user verifies the login, even if their IP address changed since then" do
          login(@user.name, "password", "1.2.3.4")
          signed_login_event = @user.user_events.login_pending_verification.last.generate_token_for(:login_verification)
          open_session.post login_verification_path, params: { signed_login_event: signed_login_event }
          post session_path, params: { session: { name: @user.name, password: "password" }}, headers: { REMOTE_ADDR: "5.6.7.8" }

          assert_redirected_to root_path
          assert_equal(@user.id, session[:user_id])
        end

        should "ask for a 2FA code as usual if the user has 2FA enabled" do
          user = create(:user_with_2fa, password: "password", allow_insecure_password: true)
          login(user.name, "password", "1.2.3.4")

          assert_response :success
          assert_nil(session[:user_id])
          assert_equal(true, user.user_events.totp_login_pending_verification.exists?)
          assert_no_enqueued_jobs
        end

        should "stop sending login verification emails after too many logins" do
          Danbooru.config.stubs(:rate_limits_enabled?).returns(true)

          assert_enqueued_jobs(3, only: MailDeliveryJob) do
            5.times do |n|
              login(@user.name, "password", "1.2.#{n}.4")
              assert_match(/Check your email to verify this login/, response.body)
            end
          end
        end

        should "not reveal that the password was in a data breach when the password is wrong for the account" do
          user = create(:user, password: "different_password", allow_insecure_password: true)
          login(user.name, "password", "1.2.3.4")

          assert_response 401
          assert_match(/Incorrect username or password/, response.body)
          assert_no_match(/data breach/, response.body)
        end

        should "allow logins from a new IP address if the site can't send email" do
          Danbooru.config.stubs(:mail_delivery_url).returns(nil)
          login(@user.name, "password", "1.2.3.4")

          assert_redirected_to root_path
          assert_equal(@user.id, session[:user_id])
          assert_no_enqueued_jobs
        end

        should "not ask users who must enable 2FA to change their password before they enable it" do
          Danbooru.config.stubs(:require_2fa_for_approvers?).returns(true)
          Danbooru.config.stubs(:mail_delivery_url).returns(nil)
          user = create(:approver_user, password: "password", allow_insecure_password: true)
          create(:user_event, user: user, category: :login, ip_addr: "1.2.3.4")
          login(user.name, "password", "1.2.3.4")
          assert_equal(user.id, session[:user_id])

          get confirm_password_session_path
          assert_response :success
          assert_select ".insecure-password-notice", count: 0
        end

        should "allow logins from a new IP address if the data breach check fails" do
          stub_request(:get, "https://api.pwnedpasswords.com/range/5BAA6").to_return(status: 503)
          login(@user.name, "password", "1.2.3.4")

          assert_redirected_to root_path
          assert_equal(@user.id, session[:user_id])

          get user_path(@user)
          assert_select ".insecure-password-notice", count: 0
        end
      end

      should "rate limit logins to 10, then 1 per 5 minutes, per IP" do
        Danbooru.config.stubs(:rate_limits_enabled?).returns(true)
        freeze_time

        10.times do
          post session_path, params: { session: { name: @user.name, password: "password" }}, headers: { REMOTE_ADDR: "1.2.3.4" }

          assert_redirected_to root_path
          assert_equal(@user.id, session[:user_id])

          reset! # clear session id
        end

        post session_path, params: { session: { name: @user.name, password: "password" }}, headers: { REMOTE_ADDR: "1.2.3.4" }
        assert_response 429
        assert_not_equal(@user.id, session[:user_id])

        travel 4.minutes
        post session_path, params: { session: { name: @user.name, password: "password" }}, headers: { REMOTE_ADDR: "1.2.3.4" }
        assert_response 429
        assert_not_equal(@user.id, session[:user_id])

        travel 65.seconds
        post session_path, params: { session: { name: @user.name, password: "password" }}, headers: { REMOTE_ADDR: "1.2.3.4" }
        assert_redirected_to root_path
        assert_equal(@user.id, session[:user_id])
      end

      should "rate limit logins to 10, then 1 per 5 minutes, per IPv4 /24 subnet" do
        Danbooru.config.stubs(:rate_limits_enabled?).returns(true)
        freeze_time

        10.times do |n|
          post session_path, params: { session: { name: @user.name, password: "password" }}, headers: { REMOTE_ADDR: "1.2.3.#{n}" }

          assert_redirected_to root_path
          assert_equal(@user.id, session[:user_id])

          reset! # clear session id
        end

        post session_path, params: { session: { name: @user.name, password: "password" }}, headers: { REMOTE_ADDR: "1.2.3.21" }
        assert_response 429
        assert_not_equal(@user.id, session[:user_id])

        travel 4.minutes
        post session_path, params: { session: { name: @user.name, password: "password" }}, headers: { REMOTE_ADDR: "1.2.3.22" }
        assert_response 429
        assert_not_equal(@user.id, session[:user_id])

        travel 65.seconds
        post session_path, params: { session: { name: @user.name, password: "password" }}, headers: { REMOTE_ADDR: "1.2.3.23" }
        assert_redirected_to root_path
        assert_equal(@user.id, session[:user_id])
      end

      should "rate limit logins to 10, then 1 per 5 minutes, per IPv6 /64 subnet" do
        Danbooru.config.stubs(:rate_limits_enabled?).returns(true)
        freeze_time

        10.times do |n|
          post session_path, params: { session: { name: @user.name, password: "password" }}, headers: { REMOTE_ADDR: "1:2:3:4:#{n}::1" }

          assert_redirected_to root_path
          assert_equal(@user.id, session[:user_id])

          reset! # clear session id
        end

        post session_path, params: { session: { name: @user.name, password: "password" }}, headers: { REMOTE_ADDR: "1:2:3:4:21::1" }
        assert_response 429
        assert_not_equal(@user.id, session[:user_id])

        travel 4.minutes
        post session_path, params: { session: { name: @user.name, password: "password" }}, headers: { REMOTE_ADDR: "1:2:3:4:22::1" }
        assert_response 429
        assert_not_equal(@user.id, session[:user_id])

        travel 65.seconds
        post session_path, params: { session: { name: @user.name, password: "password" }}, headers: { REMOTE_ADDR: "1:2:3:4:23::1" }
        assert_redirected_to root_path
        assert_equal(@user.id, session[:user_id])
      end

      context "per account" do
        setup do
          Danbooru.config.stubs(:rate_limits_enabled?).returns(true)
          freeze_time
        end

        should "rate limit logins to 10, then 1 per 5 minutes, across all IPs" do
          10.times do |n|
            login(@user.name, "wrong", "10.0.#{n}.1")
            assert_response 401
          end

          login(@user.name, "password", "10.1.0.1")
          assert_response 429
          assert_nil(session[:user_id])

          travel 4.minutes
          login(@user.name, "password", "10.1.1.1")
          assert_response 429

          travel 65.seconds
          login(@user.name, "password", "10.1.2.1")
          assert_redirected_to root_path
          assert_equal(@user.id, session[:user_id])
        end

        should "not share a rate limit between a user's email address and username" do
          10.times do |n|
            login("foobar@gmail.com", "wrong", "10.0.#{n}.1")
            assert_response 401
          end

          login("foobar@gmail.com", "wrong", "10.1.0.1")
          assert_response 429

          login(@user.name, "wrong", "10.1.1.1")
          assert_response 401

          login(@user.name, "password", "10.1.2.1")
          assert_redirected_to root_path
          assert_equal(@user.id, session[:user_id])
        end

        should "not share a rate limit between a user's username and email address" do
          10.times do |n|
            login(@user.name, "wrong", "10.0.#{n}.1")
            assert_response 401
          end

          login(@user.name, "wrong", "10.1.0.1")
          assert_response 429

          login("foobar@gmail.com", "wrong", "10.1.1.1")
          assert_response 401

          login("foobar@gmail.com", "password", "10.1.2.1")
          assert_redirected_to root_path
          assert_equal(@user.id, session[:user_id])
        end

        should "share a rate limit across normalized variants of the same email address" do
          5.times { |n| login("Foo.Bar+nospam@Googlemail.com", "wrong", "10.0.#{n}.1") }
          5.times { |n| login("f.o.o.b.a.r+other@gmail.com", "wrong", "10.1.#{n}.1") }

          login("foobar@gmail.com", "password", "10.2.0.1")
          assert_response 429
        end

        should "share a rate limit across normalized variants of the same username" do
          5.times { |n| login(@user.name.upcase, "wrong", "10.0.#{n}.1") }
          5.times { |n| login(" #{@user.name} ", "wrong", "10.1.#{n}.1") }

          login(@user.name, "password", "10.2.0.1")
          assert_response 429
        end

        should "rate limit very long names without error" do
          login(SecureRandom.hex(2000), "wrong", "10.0.0.1")
          assert_response 401

          login("#{"a" * 4000}@example.com", "wrong", "10.0.1.1")
          assert_response 401
        end

        should "limit each account separately" do
          10.times { |n| login(@user.name, "wrong", "10.0.#{n}.1") }

          other_user = create(:user, password: "password")
          login(other_user.name, "password", "10.1.0.1")
          assert_redirected_to root_path
          assert_equal(other_user.id, session[:user_id])
        end

        should "not trust a session the user logged in from before when it's on a new IP" do
          login(@user.name, "password", "10.9.0.1")
          delete session_path
          10.times { |n| open_session.post session_path, params: { session: { name: @user.name, password: "wrong" }}, headers: { REMOTE_ADDR: "10.0.#{n}.1" } }

          post session_path, params: { session: { name: @user.name, password: "password" }}, headers: { REMOTE_ADDR: "10.1.0.1" }
          assert_response 429
        end

        context "from an IP the user has logged in from before" do
          setup do
            login(@user.name, "password", "10.9.0.1")
            10.times { |n| login(@user.name, "wrong", "10.0.#{n}.1") }
          end

          should "not be blocked by attempts from other IPs" do
            login(@user.name, "password", "10.9.0.1")
            assert_redirected_to root_path
            assert_equal(@user.id, session[:user_id])
          end

          should "be blocked if the IP is a proxy" do
            Danbooru::IpAddress.any_instance.stubs(:is_proxy?).returns(true)

            login(@user.name, "password", "10.9.0.1")
            assert_response 429
          end
        end

        should "not trust an IP that only had failed logins" do
          login(@user.name, "wrong", "10.9.0.1")
          10.times { |n| login(@user.name, "wrong", "10.0.#{n}.1") }

          login(@user.name, "password", "10.9.0.1")
          assert_response 429
        end

        should "rate limit logins to nonexistent accounts the same way" do
          10.times do |n|
            login("nobody", "wrong", "10.0.#{n}.1")
            assert_response 401
          end

          login("nobody", "wrong", "10.1.0.1")
          assert_response 429
        end
      end
    end

    context "verify_totp action" do
      should "treat a totp[user_id] param that isn't a string as an invalid signature" do
        post verify_totp_session_path, params: { totp: { user_id: "x", code: "123456" }}
        assert_redirected_to login_path
        assert_equal("Login expired. Login again to continue", flash[:notice])

        post verify_totp_session_path, params: { totp: { user_id: ["x"], code: "123456" }}
        assert_redirected_to login_path

        post verify_totp_session_path, params: { totp: { user_id: { a: "x" }, code: "123456" }}
        assert_redirected_to login_path

        post verify_totp_session_path(format: :html), params: { totp: { user_id: 123, code: "123456" }}, as: :json
        assert_redirected_to login_path
      end

      should "treat a totp[code] param that isn't a string as a missing code" do
        @user = create(:user_with_2fa, password: "password")

        post verify_totp_session_path, params: { totp: { user_id: verify_totp_token(@user), code: [@user.totp.code] }}
        assert_response :success
        assert_nil(session[:user_id])

        post verify_totp_session_path, params: { totp: { user_id: verify_totp_token(@user), code: { a: @user.totp.code }}}
        assert_response :success
        assert_nil(session[:user_id])
      end

      should "treat a totp[code] param that is the wrong number as an incorrect code" do
        @user = create(:user_with_2fa, password: "password")
        post verify_totp_session_path(format: :html), params: { totp: { user_id: verify_totp_token(@user), code: 1 }}, as: :json

        assert_response :success
        assert_nil(session[:user_id])
      end

      should "ignore a totp[url] param that isn't a string" do
        @user = create(:user_with_2fa, password: "password")

        post verify_totp_session_path, params: { totp: { user_id: verify_totp_token(@user), code: @user.totp.code, url: [users_path] }}
        assert_redirected_to root_path
        assert_equal(@user.id, session[:user_id])
      end

      should "return 400 for a totp param that isn't a hash" do
        post verify_totp_session_path, params: { totp: ["x"] }
        assert_response 400
      end

      should "not redirect to javascript: URLs" do
        @user = create(:user_with_2fa, password: "password")
        post verify_totp_session_path, params: { totp: { user_id: verify_totp_token(@user), code: @user.totp.code, url: "javascript://www.example.com/%0Aalert(1)" }}

        assert_redirected_to root_path
        assert_equal(@user.id, session[:user_id])
      end

      should "not log IP banned users in" do
        @user = create(:user_with_2fa, password: "password")
        create(:ip_ban, category: :full, ip_addr: "1.2.3.4")
        post verify_totp_session_path, params: { totp: { user_id: verify_totp_token(@user), code: @user.totp.code }}, headers: { REMOTE_ADDR: "1.2.3.4" }

        assert_response 403
        assert_nil(session[:user_id])
      end

      should "log IP banned moderators in" do
        @mod = create(:user_with_2fa, level: User::Levels::MODERATOR, password: "password")
        create(:ip_ban, category: :full, ip_addr: "1.2.3.4")
        post verify_totp_session_path, params: { totp: { user_id: verify_totp_token(@mod), code: @mod.totp.code }}, headers: { REMOTE_ADDR: "1.2.3.4" }

        assert_redirected_to root_path
        assert_equal(@mod.id, session[:user_id])
      end

      should "log the user in if they enter the correct 2FA code" do
        @user = create(:user_with_2fa, password: "password")

        freeze_time
        post verify_totp_session_path, params: { totp: { user_id: verify_totp_token(@user), code: @user.totp.code, url: users_path }}

        assert_redirected_to users_path
        assert_equal(@user.id, session[:user_id])
        assert_equal(@user.login_sessions.last.login_id, session[:login_id])
        assert_nil(session[:last_authenticated_at])
        assert_equal(Time.now.utc.inspect, @user.reload.last_logged_in_at.utc.inspect)
        assert_equal("127.0.0.1", @user.last_ip_addr.to_s)
        assert_equal(true, @user.user_events.totp_login.exists?(login_session_id: session[:login_id]))
      end

      should "show the 2FA page after the user enters their password, and log them in with the correct 2FA code" do
        @user = create(:user_with_2fa, password: "password")

        post session_path, params: { session: { name: @user.name, password: "password" }}
        assert_response :success
        assert_nil(session[:user_id])

        token = css_select("input[name='totp[user_id]']").first["value"]
        post verify_totp_session_path, params: { totp: { user_id: token, code: @user.totp.code, url: users_path }}

        assert_redirected_to users_path
        assert_equal(@user.id, session[:user_id])
      end

      should "not accept a 2FA code that has already been used" do
        @user = create(:user_with_2fa, password: "password")
        freeze_time
        code = @user.totp.code

        post verify_totp_session_path, params: { totp: { user_id: verify_totp_token(@user), code: code, url: users_path }}
        assert_redirected_to users_path

        reset! # start a new session
        post verify_totp_session_path, params: { totp: { user_id: verify_totp_token(@user), code: code, url: users_path }}

        assert_response :success
        assert_match(/has already been used/, response.body)
        assert_nil(session[:user_id])
        assert_equal(1, @user.login_sessions.count)
        assert_equal(true, @user.user_events.totp_failed_login.exists?)
      end

      should "not accept a 2FA code that is older than the last used code" do
        @user = create(:user_with_2fa, password: "password")
        freeze_time
        old_code = travel_to(30.seconds.ago) { @user.totp.code }

        post verify_totp_session_path, params: { totp: { user_id: verify_totp_token(@user), code: @user.totp.code, url: users_path }}
        assert_redirected_to users_path

        reset! # start a new session
        post verify_totp_session_path, params: { totp: { user_id: verify_totp_token(@user), code: old_code, url: users_path }}

        assert_response :success
        assert_nil(session[:user_id])
      end

      should "accept the next 2FA code after a code has been used" do
        @user = create(:user_with_2fa, password: "password")
        freeze_time

        post verify_totp_session_path, params: { totp: { user_id: verify_totp_token(@user), code: @user.totp.code, url: users_path }}
        assert_redirected_to users_path

        travel 30.seconds
        reset! # start a new session
        post verify_totp_session_path, params: { totp: { user_id: verify_totp_token(@user), code: @user.totp.code, url: users_path }}

        assert_redirected_to users_path
        assert_equal(@user.id, session[:user_id])
      end

      should "not log the user in if 2FA was disabled after they entered their password" do
        @user = create(:user_with_2fa, password: "password")
        token = verify_totp_token(@user)
        code = @user.totp.code
        @user.update!(totp_secret: nil, backup_codes: nil)

        post verify_totp_session_path, params: { totp: { user_id: token, code: code, url: users_path }}

        assert_redirected_to login_path(url: users_path)
        assert_nil(session[:user_id])
        assert_equal(true, @user.user_events.totp_failed_login.exists?)
      end

      should "not accept a 2FA token from a different session" do
        @user = create(:user_with_2fa, password: "password")
        token = verify_totp_token(@user)

        reset! # start a new session
        post verify_totp_session_path, params: { totp: { user_id: token, code: @user.totp.code, url: users_path }}

        assert_redirected_to login_path
        assert_nil(session[:user_id])
        assert_equal(false, @user.login_sessions.exists?)
      end

      should "not accept an expired 2FA token" do
        @user = create(:user_with_2fa, password: "password")
        token = verify_totp_token(@user)

        travel 11.minutes
        post verify_totp_session_path, params: { totp: { user_id: token, code: @user.totp.code, url: users_path }}

        assert_redirected_to login_path
        assert_nil(session[:user_id])
        assert_equal(false, @user.login_sessions.exists?)
      end

      should "not accept an invalid 2FA token" do
        post verify_totp_session_path, params: { totp: { user_id: "invalid", code: "123456", url: users_path }}

        assert_redirected_to login_path
        assert_nil(session[:user_id])
      end

      should "log the user in if they enter a 2FA code that was generated less than 30 seconds ago" do
        @user = create(:user_with_2fa, password: "password")
        code = travel_to(25.seconds.ago) { @user.totp.code }

        post verify_totp_session_path, params: { totp: { user_id: verify_totp_token(@user), code: code, url: users_path }}

        assert_redirected_to users_path
        assert_equal(@user.id, session[:user_id])
        assert_equal(@user.login_sessions.last.login_id, session[:login_id])
        assert_equal("127.0.0.1", @user.reload.last_ip_addr.to_s)
        assert_equal(true, @user.user_events.totp_login.exists?(login_session_id: session[:login_id]))
      end

      should "log the user in if they enter a 2FA code that was generated less than 30 seconds in the future" do
        @user = create(:user_with_2fa, password: "password")
        code = travel_to(25.seconds.from_now) { @user.totp.code }

        post verify_totp_session_path, params: { totp: { user_id: verify_totp_token(@user), code: code, url: users_path }}

        assert_redirected_to users_path
        assert_equal(@user.id, session[:user_id])
        assert_equal(@user.login_sessions.last.login_id, session[:login_id])
        assert_equal("127.0.0.1", @user.reload.last_ip_addr.to_s)
        assert_equal(true, @user.user_events.totp_login.exists?(login_session_id: session[:login_id]))
      end

      should "not log the user in if they enter an incorrect 2FA code" do
        @user = create(:user_with_2fa, password: "password")

        post verify_totp_session_path, params: { totp: { user_id: verify_totp_token(@user), code: "invalid", url: users_path }}

        assert_response :success
        assert_nil(session[:user_id])
        assert_nil(session[:login_id])
        assert_nil(session[:last_authenticated_at])
        assert_equal(false, @user.login_sessions.exists?)
        assert_equal(true, @user.user_events.totp_failed_login.exists?(login_session_id: nil))
      end

      should "not log in a user without backup codes when the 2FA code is wrong" do
        user = create(:user_with_2fa, password: "password", backup_codes: nil)
        post session_path, params: { session: { name: user.name, password: "password" }}
        token = css_select("input[name='totp[user_id]']").first["value"]

        post verify_totp_session_path, params: { totp: { user_id: token, code: "12345678", url: users_path }}

        assert_response :success
        assert_nil(session[:user_id])
        assert_equal(true, user.user_events.totp_failed_login.exists?)
      end

      should "not log the user in if they enter a 2FA code that was generated more than a minute ago" do
        @user = create(:user_with_2fa, password: "password")
        code = travel_to(65.seconds.ago) { @user.totp.code }

        post verify_totp_session_path, params: { totp: { user_id: verify_totp_token(@user), code: code, url: users_path }}

        assert_response :success
        assert_nil(session[:user_id])
        assert_nil(session[:login_id])
        assert_nil(session[:last_authenticated_at])
        assert_equal(false, @user.login_sessions.exists?)
        assert_equal(true, @user.user_events.totp_failed_login.exists?(login_session_id: nil))
      end

      should "not log the user in if they enter a 2FA code that was generated more than a minute in the future" do
        @user = create(:user_with_2fa, password: "password")
        code = travel_to(65.seconds.from_now) { @user.totp.code }

        post verify_totp_session_path, params: { totp: { user_id: verify_totp_token(@user), code: code, url: users_path }}

        assert_response :success
        assert_nil(session[:user_id])
        assert_nil(session[:login_id])
        assert_nil(session[:last_authenticated_at])
        assert_equal(false, @user.login_sessions.exists?)
        assert_equal(true, @user.user_events.totp_failed_login.exists?(login_session_id: nil))
      end

      should "limit 2FA attempts to 20 per IP, then 1 per 5 minutes" do
        users = create_list(:user_with_2fa, 3, password: "password")
        Danbooru.config.stubs(:rate_limits_enabled?).returns(true)
        freeze_time

        20.times do |n|
          post verify_totp_session_path, params: { totp: { user_id: verify_totp_token(users[n / 10]), code: "wrong", url: users_path }}
          assert_response :success
        end

        post verify_totp_session_path, params: { totp: { user_id: verify_totp_token(users[2]), code: "wrong", url: users_path }}
        assert_response 429

        travel 4.minutes
        post verify_totp_session_path, params: { totp: { user_id: verify_totp_token(users[2]), code: "wrong", url: users_path }}
        assert_response 429

        travel 9.minutes
        post verify_totp_session_path, params: { totp: { user_id: verify_totp_token(users[2]), code: "wrong", url: users_path }}
        assert_response :success
      end

      should "not log the user in if the account has made too many 2FA attempts" do
        @user = create(:user_with_2fa, password: "password")
        User.any_instance.stubs(:limit_2fa_attempts!).raises(RateLimiter::RateLimitError)

        post verify_totp_session_path, params: { totp: { user_id: verify_totp_token(@user), code: @user.totp.code, url: users_path }}

        assert_response 429
        assert_nil(session[:user_id])
        assert_equal(false, @user.login_sessions.exists?)
      end

      context "when given a backup code" do
        should "log the user in if they enter a correct backup code" do
          @user = create(:user_with_2fa)
          backup_code = @user.backup_codes.first

          freeze_time
          post verify_totp_session_path, params: { totp: { user_id: verify_totp_token(@user), code: backup_code, url: users_path }}

          assert_redirected_to users_path
          assert_equal(@user.id, session[:user_id])
          assert_equal(@user.login_sessions.last.login_id, session[:login_id])
          assert_nil(session[:last_authenticated_at])
          assert_equal(Time.now.utc.inspect, @user.reload.last_logged_in_at.utc.inspect)
          assert_equal("127.0.0.1", @user.last_ip_addr.to_s)

          assert_equal(false, @user.reload.backup_codes.include?(backup_code))
          assert_equal(true, @user.user_events.backup_code_login.exists?(login_session_id: session[:login_id]))
        end

        should "not log the user in if they enter an incorrect backup code" do
          @user = create(:user_with_2fa)
          backup_code = "99999999"

          post verify_totp_session_path, params: { totp: { user_id: verify_totp_token(@user), code: backup_code, url: users_path }}

          assert_response :success
          assert_nil(session[:user_id])
          assert_nil(session[:login_id])
          assert_nil(session[:last_authenticated_at])
          assert_equal(false, @user.login_sessions.exists?)
          assert_equal(true, @user.user_events.totp_failed_login.exists?(login_session_id: nil))
        end

        should "not log the user in if they enter a used backup code" do
          @user = create(:user_with_2fa, backup_codes: [1111_1111, 2222_2222, 3333_3333])
          backup_code = 1111_1111

          post verify_totp_session_path, params: { totp: { user_id: verify_totp_token(@user), code: backup_code, url: users_path }}
          assert_redirected_to users_path
          assert_equal(@user.id, session[:user_id])

          delete_auth session_path, @user
          assert_nil(session[:user_id])

          post verify_totp_session_path, params: { totp: { user_id: verify_totp_token(@user), code: backup_code, url: users_path }}

          assert_response :success
          assert_nil(session[:user_id])
          assert_nil(session[:login_id])
          assert_nil(session[:last_authenticated_at])
          assert_equal(true, @user.user_events.totp_failed_login.exists?(login_session_id: nil))
        end

        should "not log the user in or use up the code if they enter a backup code with extra characters" do
          user = create(:user_with_2fa, backup_codes: [1111_1111, 2222_2222, 3333_3333])
          post verify_totp_session_path, params: { totp: { user_id: verify_totp_token(user), code: "11111111abc", url: users_path }}
          assert_nil(session[:user_id])

          post verify_totp_session_path, params: { totp: { user_id: verify_totp_token(user), code: "11111111.9", url: users_path }}
          assert_nil(session[:user_id])
          assert_equal([1111_1111, 2222_2222, 3333_3333], user.reload.backup_codes)

          post verify_totp_session_path, params: { totp: { user_id: verify_totp_token(user), code: " 11111111 ", url: users_path }}
          assert_equal(user.id, session[:user_id])
          assert_not_includes(user.reload.backup_codes, 1111_1111)
        end
      end
    end

    context "confirm_password action" do
      should "render for a logged in user" do
        get_auth confirm_password_session_path, @user
        assert_response :success
        assert_equal("no-store", response.headers["Cache-Control"])
      end

      should "fail for an API key" do
        get confirm_password_session_path(format: :json), headers: api_key_headers(@user)

        assert_response 403
      end

      should "fail for a user who is not logged in" do
        get confirm_password_session_path

        assert_response 403
      end
    end

    context "reauthenticate action" do
      context "for a user with 2FA enabled" do
        setup do
          @user = create(:user_with_2fa, password: "password")
        end

        should "not redirect to javascript: URLs" do
          travel_to(1.day.ago) { login_as(@user) }
          post reauthenticate_session_path, params: { session: { password: "password", verification_code: @user.totp.code, url: "javascript://www.example.com/%0Aalert(1)" }}

          assert_redirected_to root_path
        end

        should "succeed if the user enters the right password and 2FA code" do
          travel_to(1.day.ago) { login_as(@user) }
          post reauthenticate_session_path, params: { session: { password: "password", verification_code: @user.totp.code, url: users_path }}

          assert_redirected_to users_path
          assert_equal(true, Time.zone.parse(session[:last_authenticated_at]) > 1.second.ago)
          assert_equal(true, @user.user_events.totp_reauthenticate.exists?(login_session_id: @user.login_sessions.last.login_id))
        end

        should "fail if the user enters a 2FA code that has already been used" do
          travel_to(1.day.ago) { login_as(@user) }
          freeze_time
          code = @user.totp.code

          post reauthenticate_session_path, params: { session: { password: "password", verification_code: code, url: users_path }}
          assert_redirected_to users_path

          post reauthenticate_session_path, params: { session: { password: "password", verification_code: code, url: users_path }}

          assert_response :success
          assert_match(/has already been used/, response.body)
          assert_select "link[rel=canonical][href=?]", reauthenticate_session_url
          assert_equal(true, @user.user_events.totp_failed_reauthenticate.exists?)
        end

        should "say that a wrong 2FA code is incorrect, not already used" do
          login_as(@user)
          post reauthenticate_session_path, params: { session: { password: "password", verification_code: "wrong" }}

          assert_response :success
          assert_match(/is incorrect/, response.body)
          assert_no_match(/has already been used/, response.body)
        end

        should "succeed if the user enters the right password and backup code" do
          backup_code = @user.backup_codes.first

          travel_to(1.day.ago) { login_as(@user) }
          post reauthenticate_session_path, params: { session: { password: "password", verification_code: backup_code, url: users_path }}

          assert_redirected_to users_path
          assert_equal(true, Time.zone.parse(session[:last_authenticated_at]) > 1.second.ago)
          assert_equal(false, @user.reload.backup_codes.include?(backup_code))
          assert_equal(true, @user.user_events.backup_code_reauthenticate.exists?(login_session_id: @user.login_sessions.last.login_id))
        end

        should "fail if the user enters the right password but the wrong 2FA code" do
          travel_to(1.day.ago) { login_as(@user, reauthenticate: true) }
          post reauthenticate_session_path, params: { session: { password: "password", verification_code: "wrong", url: users_path }}

          assert_response :success
          assert_equal(true, Time.zone.parse(session[:last_authenticated_at]) < 1.second.ago)
          assert_equal(true, @user.user_events.totp_failed_reauthenticate.exists?(login_session_id: @user.login_sessions.last.login_id))
        end

        should "fail if the user enters the wrong password and the right 2FA code" do
          travel_to(1.day.ago) { login_as(@user, reauthenticate: true) }
          post reauthenticate_session_path, params: { session: { password: "wrong", verification_code: @user.totp.code, url: users_path }}

          assert_response :success
          assert_equal(true, Time.zone.parse(session[:last_authenticated_at]) < 1.second.ago)
          assert_equal(true, @user.user_events.failed_reauthenticate.exists?(login_session_id: @user.login_sessions.last.login_id))
        end

        should "fail if the user enters the right password and the wrong backup code" do
          backup_code = "99999999"

          travel_to(1.day.ago) { login_as(@user, reauthenticate: true) }
          post reauthenticate_session_path, params: { session: { password: "password", verification_code: backup_code, url: users_path }}

          assert_response :success
          assert_equal(true, Time.zone.parse(session[:last_authenticated_at]) < 1.second.ago)
          assert_equal(true, @user.user_events.totp_failed_reauthenticate.exists?(login_session_id: @user.login_sessions.last.login_id))
        end

        should "fail if the user enters the wrong password and the right backup code" do
          backup_code = @user.backup_codes.first

          travel_to(1.day.ago) { login_as(@user, reauthenticate: true) }
          post reauthenticate_session_path, params: { session: { password: "wrong", verification_code: backup_code, url: users_path }}

          assert_response :success
          assert_equal(true, Time.zone.parse(session[:last_authenticated_at]) < 1.second.ago)
          assert_equal(true, @user.user_events.failed_reauthenticate.exists?(login_session_id: @user.login_sessions.last.login_id))
        end

        should "fail if the account has made too many 2FA attempts" do
          travel_to(1.day.ago) { login_as(@user, reauthenticate: true) }
          User.any_instance.stubs(:limit_2fa_attempts!).raises(RateLimiter::RateLimitError)
          post reauthenticate_session_path, params: { session: { password: "password", verification_code: @user.totp.code, url: users_path }}

          assert_response 429
          assert_equal(true, Time.zone.parse(session[:last_authenticated_at]) < 1.second.ago)
        end

        should "only count a wrong code as a 2FA attempt if the password was right" do
          travel_to(1.day.ago) { login_as(@user) }
          Danbooru.config.stubs(:rate_limits_enabled?).returns(true)

          post reauthenticate_session_path, params: { session: { password: "wrong", verification_code: "wrong", url: users_path }}
          assert_response :success
          assert_equal(false, RateLimit.exists?(action: "users:verify_2fa", key: @user.cache_key))

          post reauthenticate_session_path, params: { session: { password: "password", verification_code: "wrong", url: users_path }}
          assert_response :success
          assert_equal(true, RateLimit.exists?(action: "users:verify_2fa", key: @user.cache_key))
        end
      end

      should "share a rate limit with logins" do
        Danbooru.config.stubs(:rate_limits_enabled?).returns(true)
        freeze_time

        10.times { login(@user.name, "password", "1.2.3.4") }
        assert_redirected_to root_path

        post reauthenticate_session_path, params: { session: { password: "password", url: users_path }}, headers: { REMOTE_ADDR: "1.2.3.4" }
        assert_response 429
      end

      context "for a user without 2FA enabled" do
        should "succeed if the user enters the right password" do
          travel_to(1.day.ago) { login_as(@user) }
          post reauthenticate_session_path, params: { session: { password: "password", url: users_path }}

          assert_redirected_to users_path
          assert_equal(true, Time.zone.parse(session[:last_authenticated_at]) > 1.second.ago)
          assert_equal(@user.login_sessions.last.login_id, session[:login_id])
          assert_equal(true, @user.user_events.reauthenticate.exists?(login_session_id: @user.login_sessions.last.login_id))
        end

        should "ask the user to change their password if it was in a data breach" do
          login_as(@user)
          Danbooru.config.stubs(:pwned_passwords_enabled?).returns(true)
          post reauthenticate_session_path, params: { session: { password: "password", url: users_path }}
          assert_redirected_to users_path

          get user_path(@user)
          assert_select ".insecure-password-notice"
        end

        should "stop asking the user to change their password after they enable 2FA" do
          login_as(@user)
          Danbooru.config.stubs(:pwned_passwords_enabled?).returns(true)
          post reauthenticate_session_path, params: { session: { password: "password", url: users_path }}
          @user.update!(totp_secret: TOTP.generate_secret)

          get user_path(@user)
          assert_select ".insecure-password-notice", count: 0
        end

        should "stop asking the user to change their password after it's changed to a safe one" do
          login_as(@user)
          Danbooru.config.stubs(:pwned_passwords_enabled?).returns(true)
          post reauthenticate_session_path, params: { session: { password: "password", url: users_path }}
          @user.update!(password: "unbreached password 373317")
          post reauthenticate_session_path, params: { session: { password: "unbreached password 373317", url: users_path }}

          get user_path(@user)
          assert_select ".insecure-password-notice", count: 0
        end

        should "fail if the user enters the wrong password" do
          travel_to(1.day.ago) { login_as(@user, reauthenticate: true) }
          post reauthenticate_session_path, params: { session: { password: "wrong", url: users_path }}

          assert_response :success
          assert_equal(true, Time.zone.parse(session[:last_authenticated_at]) < 1.second.ago)
          assert_equal(true, @user.user_events.failed_reauthenticate.exists?(login_session_id: @user.login_sessions.last.login_id))
        end
      end

      context "for an API key" do
        should "fail" do
          post reauthenticate_session_path(format: :json), params: { session: { password: "password" }}, headers: api_key_headers(@user)

          assert_response 403
          assert_nil(session[:last_authenticated_at])
          assert_equal(false, @user.user_events.reauthenticate.exists?)
        end
      end

      context "for a user who is not logged in" do
        should "fail" do
          post reauthenticate_session_path, params: { session: { password: "password", url: users_path }}

          assert_response 403
          assert_nil(session[:user_id])
        end
      end
    end

    context "the CSRF token" do
      setup do
        ActionController::Base.allow_forgery_protection = true
      end

      teardown do
        ActionController::Base.allow_forgery_protection = false
      end

      should "change when the user logs in or out" do
        get login_path
        old_token = csrf_token
        post session_path, params: { session: { name: @user.name, password: "password" }}, headers: { "X-CSRF-Token": old_token }
        assert_equal(@user.id, session[:user_id])

        delete session_path, headers: { "X-CSRF-Token": old_token }
        assert_response 403
        assert_equal(@user.id, session[:user_id])

        get confirm_password_session_path
        old_token = csrf_token
        delete session_path, headers: { "X-CSRF-Token": old_token }
        assert_redirected_to root_path
        assert_nil(session[:user_id])

        post session_path, params: { session: { name: @user.name, password: "password" }}, headers: { "X-CSRF-Token": old_token }
        assert_response 403
        assert_nil(session[:user_id])
      end

      should "not change when the user's login session was ended from another session" do
        get login_path
        post session_path, params: { session: { name: @user.name, password: "password" }}, headers: { "X-CSRF-Token": csrf_token }
        get confirm_password_session_path
        old_token = csrf_token

        @user.login_sessions.active.each(&:revoke!)
        get login_path
        assert_nil(session[:user_id])

        post session_path, params: { session: { name: @user.name, password: "password" }}, headers: { "X-CSRF-Token": old_token }
        assert_redirected_to root_path
        assert_equal(@user.id, session[:user_id])
      end
    end

    context "destroy action" do
      should "log the user out" do
        freeze_time
        delete_auth session_path, @user

        assert_redirected_to root_path
        assert_equal('"cache"', response.headers["Clear-Site-Data"])
        assert_equal("no-store", response.headers["Cache-Control"])
        assert_nil(session[:user_id])
        assert_nil(session[:login_id])
        assert_nil(session[:last_authenticated_at])
        assert_equal("logged_out", @user.login_sessions.last.status)
        assert_equal(Time.now.utc.inspect, @user.login_sessions.last.last_seen_at.utc.inspect)
        assert_equal("logout", @user.user_events.last.category)
        assert_equal(@user.login_sessions.last.login_id, @user.user_events.last.login_session_id)
      end

      should "log out a user who has to change their name" do
        user = build(:user, name: "foo__bar")
        user.save!(validate: false)

        delete_auth session_path, user

        assert_redirected_to root_path
        assert_nil(session[:user_id])
      end

      should "let approvers without 2FA log out" do
        Danbooru.config.stubs(:require_2fa_for_approvers?).returns(true)
        login_as(create(:approver_user))

        delete session_path

        assert_redirected_to root_path
        assert_nil(session[:user_id])
      end

      should "not fail if the user is already logged out" do
        delete session_path

        assert_redirected_to root_path
        assert_equal('"cache"', response.headers["Clear-Site-Data"])
        assert_equal("no-store", response.headers["Cache-Control"])
        assert_nil(session[:user_id])
        assert_nil(session[:login_id])
        assert_nil(session[:last_authenticated_at])
        assert_equal(false, @user.login_sessions.exists?)
        assert_equal(false, @user.user_events.logout.exists?)
      end

      should "not work with an API key" do
        delete session_path(format: :json), headers: api_key_headers(@user)

        assert_response 403
        assert_equal(false, @user.user_events.logout.exists?)
      end
    end

    context "logout action" do
      should "render" do
        get_auth logout_path, @user

        assert_response :success
        assert_equal(@user.id, session[:user_id])
        assert_equal(false, @user.user_events.logout.exists?)
      end

      should "render for a user who has to change their name" do
        user = build(:user, name: "foo__bar")
        user.save!(validate: false)

        get_auth logout_path, user

        assert_response :success
      end

      should "not fail if the user is already logged out" do
        get logout_path

        assert_response :success
      end
    end
  end
end
