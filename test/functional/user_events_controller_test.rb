require "test_helper"

class UserEventsControllerTest < ActionDispatch::IntegrationTest
  context "The user events controller" do
    context "index action" do
      should "return 400 for a user_id param that isn't a string or integer" do
        @mod = create(:moderator_user)

        get_auth user_events_path(user_id: [@user.id]), @mod, reauthenticate: true
        assert_response 400

        get_auth user_events_path(user_id: { a: 1 }), @mod, as: :json, reauthenticate: true
        assert_response 400
      end

      setup do
        @user = create(:user)
        create(:user_event, user: @user, category: :login)
        create(:user_event, user: @user, category: :password_change)
        create(:user_event, user: @user, category: :logout)

        @user2 = create(:user)
        create(:user_event, user: @user2, category: :password_reset_request)
        create(:user_event, user: @user2, category: :password_reset)
      end

      should "render" do
        get_auth user_events_path, @user
        assert_response :success
        assert_equal("no-store", response.headers["Cache-Control"])
      end

      should "require moderators to confirm their password" do
        mod = create(:moderator_user)

        get_auth user_events_path, mod
        assert_redirected_to confirm_password_session_path(url: user_events_path)

        get_auth user_events_path(format: :json), mod
        assert_redirected_to confirm_password_session_path(url: user_events_path(format: :json))

        get_auth user_user_events_path(@user), mod
        assert_redirected_to confirm_password_session_path(url: user_user_events_path(@user))
      end

      should "let moderators see only their own events without confirming their password" do
        mod = create(:moderator_user)
        create(:user_event, user: mod)

        get_auth user_user_events_path(mod), mod
        assert_response :success

        get_auth user_user_events_path(mod), mod, as: :json
        assert_response :success
        assert_equal([mod.id], response.parsed_body.pluck("user_id").uniq)

        get_auth user_user_events_path(mod, search: { user_id: @user.id }), mod, as: :json
        assert_response :success
        assert_equal([], response.parsed_body)
      end

      should "return 404 on /users/:id/events if the ID isn't a whole number" do
        mod = create(:moderator_user)

        get_auth "/users/#{@user.id},#{@user2.id}/events.json", mod, reauthenticate: true
        assert_response 404

        get_auth "/users/#{@user.id}abc/events", mod, reauthenticate: true
        assert_response 404
      end

      should "not let moderators find other users' events by name on their own events page without confirming their password" do
        mod = create(:moderator_user)
        user = create(:user)
        create(:user_event, user: user)

        get_auth user_user_events_path(mod, search: { user_name: user.name }), mod, as: :json
        assert_response :success
        assert_equal([], response.parsed_body)

        get_auth user_user_events_path(mod, search: { user: { name: user.name }}), mod, as: :json
        assert_response :success
        assert_equal([], response.parsed_body)

        get_auth user_events_path(search: { user_name: user.name }), mod, as: :json, reauthenticate: true
        assert_response :success
        assert_equal([user.id], response.parsed_body.pluck("user_id").uniq)
      end

      should "only let API keys see the key owner's events" do
        mod = create(:moderator_user)
        mod_key = create(:api_key, user: mod, permitted_ip_addresses: ["5.6.7.8"])
        user_key = create(:api_key, user: @user)

        get user_events_path(format: :json), headers: { REMOTE_ADDR: "5.6.7.8", HTTP_AUTHORIZATION: "Basic #{::Base64.strict_encode64("#{mod.name}:#{mod_key.key}")}" }
        assert_redirected_to confirm_password_session_path(url: user_events_path(format: :json))

        create(:user_event, user: mod)
        get user_user_events_path(mod, format: :json), headers: { REMOTE_ADDR: "5.6.7.8", HTTP_AUTHORIZATION: "Basic #{::Base64.strict_encode64("#{mod.name}:#{mod_key.key}")}" }
        assert_response :success
        assert_equal([mod.id], response.parsed_body.pluck("user_id").uniq)

        get user_events_path(format: :json), headers: { HTTP_AUTHORIZATION: "Basic #{::Base64.strict_encode64("#{@user.name}:#{user_key.key}")}" }
        assert_response :success
        assert_equal([@user.id], response.parsed_body.pluck("user_id").uniq)
      end

      should "not return more than 100 events per page" do
        event_attributes = @user.user_events.first.attributes.except("id")
        UserEvent.insert_all!(Array.new(100) { event_attributes }) # rubocop:disable Rails/SkipsModelValidations

        get_auth user_events_path(limit: 1000), create(:moderator_user), as: :json, reauthenticate: true

        assert_response :success
        assert_equal(100, response.parsed_body.size)
      end

      should "only show the last page number when the events are filtered" do
        mod = create(:moderator_user)
        create_list(:user_event, 10, user: @user)

        get_auth user_events_path(limit: 1), mod, reauthenticate: true
        assert_response :success
        assert_select "a.paginator-page", text: "2", count: 1
        assert_select "a.paginator-page", text: UserEvent.count.to_s, count: 0

        get_auth user_events_path(limit: 1, search: { user_id: @user.id }), mod, reauthenticate: true
        assert_response :success
        assert_select "a.paginator-page", text: "13", count: 1

        get_auth user_user_events_path(@user, limit: 1), mod, reauthenticate: true
        assert_response :success
        assert_select "a.paginator-page", text: "13", count: 1
      end

      should "be rate limited for moderators" do
        get_auth user_events_path(format: :json), create(:moderator_user), reauthenticate: true
        assert_response :success
        assert_rate_limit("user_events:index", per_minute: 6, burst: 30)
      end

      should "not be rate limited for regular users" do
        get_auth user_events_path(format: :json), @user
        assert_response :success
        assert_nil(response.headers["X-Rate-Limit"])
      end

      should "only link to the user actions page for moderators" do
        get_auth user_events_path, create(:moderator_user), reauthenticate: true
        assert_select "a#subnav-user-actions[href='#{user_actions_path}']", count: 1

        get_auth user_events_path, @user
        assert_response :success
        assert_select "#subnav-user-actions", count: 0
      end

      should "show the user's navbar links to moderators on the user's events page" do
        get_auth user_user_events_path(@user), create(:moderator_user), reauthenticate: true

        assert_response :success
        assert_select "#subnav-menu a[href='#{new_dmail_path(dmail: { to_id: @user.id })}']", text: "Send message", count: 1
      end

      should "show mods all events by lower-level users and themselves" do
        @mod = create(:moderator_user)
        create(:user_event, user: @mod, category: :login)

        get_auth user_events_path, @mod, reauthenticate: true

        assert_response :success
        assert_select "tbody tr", count: UserEvent.count
      end

      should "not show builders events by lower-level users" do
        builder = create(:builder_user)
        create(:user_event, user: builder)

        get_auth user_events_path, builder, as: :json

        assert_response :success
        assert_equal([builder.id], response.parsed_body.pluck("user_id").uniq)
      end

      should "only show session IDs and user agents to mods" do
        get_auth user_events_path(search: { user_id: @user.id }), @user, as: :json
        assert_response :success
        assert_equal([false], response.parsed_body.map { |event| event.key?("session_id") || event.key?("user_agent") }.uniq)

        get_auth user_events_path(search: { user_id: @user.id }), create(:moderator_user), as: :json, reauthenticate: true
        assert_response :success
        assert_equal([true], response.parsed_body.map { |event| event.key?("session_id") && event.key?("user_agent") }.uniq)
      end

      should "show mods events with user agents that can't be parsed" do
        @mod = create(:moderator_user)
        create(:user_event, user: @user, category: :failed_login, user_agent: "Chrome/131.0.0.0")
        create(:user_event, user: @user, category: :failed_login, user_agent: "NSPlayer/abc")

        get_auth user_events_path, @mod, reauthenticate: true
        assert_response :success
        assert_select "a[title='Chrome/131.0.0.0']"
        assert_select "a[title='NSPlayer/abc']"

        get_auth user_user_events_path(@user), @mod, reauthenticate: true
        assert_response :success
        assert_select "a[title='Chrome/131.0.0.0']"
        assert_select "a[title='NSPlayer/abc']"
      end

      should "show moderators the session of a failed login from a browser without cookies" do
        post session_path, params: { session: { name: @user.name, password: "wrong" }}
        event = @user.user_events.failed_login.sole
        assert_match(/\A\h{32}\z/, event.session_id)

        get_auth user_events_path(mode: "table"), create(:moderator_user), reauthenticate: true
        assert_response :success
        assert_select "tr[data-id='#{event.id}'] a", text: event.session_id.first(7)
      end

      should "describe every category of event in list mode" do
        UserEvent.categories.each_key { |category| create(:user_event, user: @user2, category: category) }

        get_auth user_user_events_path(@user2, limit: 100), create(:moderator_user), reauthenticate: true

        assert_response :success
        assert_select "#p-list-listing a[href='#{user_path(@user2)}']", text: @user2.name, count: @user2.user_events.count
      end

      should "describe every category of event in table mode" do
        messages = {
          login: "Logged in.",
          login_pending_verification: "Tried to login. Awaiting email verification.",
          login_verification: "Verified a login.",
          login_location_verified: "Can now login from this location.",
          reauthenticate: "Reauthenticated.",
          failed_login: "Had a failed login attempt.",
          failed_reauthenticate: "Entered an incorrect password.",
          logout: "Logged out.",
          login_session_revoke: "Logged out another session.",
          user_creation: "Created their account.",
          user_deletion: "Deleted their account.",
          user_undeletion: "Had their account undeleted.",
          password_reset_request: "Had a password reset requested.",
          password_reset: "Reset their password.",
          password_change: "Changed their password.",
          email_change: "Changed their email address.",
          email_verification: "Verified their email address.",
          totp_enable: "Enabled 2FA.",
          totp_update: "Changed their 2FA secret.",
          totp_disable: "Disabled 2FA.",
          totp_login_pending_verification: "Entered their password. Awaiting 2FA verification.",
          totp_login: "Logged in with 2FA.",
          totp_reauthenticate: "Reauthenticated with 2FA.",
          totp_failed_login: "Entered an incorrect 2FA code.",
          totp_failed_reauthenticate: "Entered an incorrect 2FA code.",
          backup_code_generate: "Generated new backup codes.",
          backup_code_login: "Logged in with a backup code.",
          backup_code_reauthenticate: "Reauthenticated with a backup code.",
          api_key_create: "Created a new API key.",
          api_key_update: "Updated an API key.",
          api_key_delete: "Deleted an API key.",
          account_verification: "Verified their account.",
        }

        user = create(:user)
        UserEvent.categories.each_key { |category| create(:user_event, user: user, category: category) }
        get_auth user_events_path(limit: 100), user

        assert_response :success
        assert_equal(["Logged in.", *UserEvent.categories.keys.reverse.map { |category| messages[category.to_sym] }], css_select("td.message-column").map { |td| td.text.squish })
      end

      should "label events by banned users" do
        banned_user = create(:banned_user)
        create(:user_event, user: banned_user)

        get_auth user_events_path, create(:moderator_user), reauthenticate: true
        assert_response :success
        assert_select "tbody tr", text: /Banned/, count: 1
        assert_select "tr[data-user-id='#{banned_user.id}'] a", text: "Banned", count: 1

        get_auth user_events_path, banned_user
        assert_response :success
        assert_select "tbody tr", count: 2
        assert_select "tbody a", text: "Banned", count: 0
      end

      should "say so when a user has no events in list mode" do
        get user_events_path(mode: "list")

        assert_response :success
        assert_select "#p-list-listing h1", text: "User Events"
        assert_select "#p-list-listing p", text: "No events found."
      end

      context "for the location and browser of an event" do
        setup do
          @mod = create(:moderator_user)
          @user3 = create(:user)
        end

        should "show the city and country, and label proxies to moderators" do
          create(:user_event, user: @user3, ip_addr: "8.8.8.8")
          create(:ip_geolocation, ip_addr: "8.8.8.8", city: "Mountain View", country: "US", is_proxy: true)

          get_auth user_events_path(search: { user_id: @user3.id }), @mod, reauthenticate: true
          assert_response :success
          assert_select "td.location-column", text: /Mountain View,\s+US/
          assert_select "td.ip-address-column a", text: "8.8.8.8"
          assert_select "td.ip-address-column a", text: "Proxy"
          assert_select "td.ip-address-column a[href='#{ip_address_path("8.8.8.8")}']"

          get_auth user_user_events_path(@user3), @mod, reauthenticate: true
          assert_response :success
          assert_select "#p-list-listing a", text: "Mountain View"
          assert_select "#p-list-listing a", text: "US"
          assert_select "#p-list-listing a", text: "8.8.8.8"
          assert_select "#p-list-listing a", text: "Proxy"
          assert_select "#p-list-listing a[href='#{ip_address_path("8.8.8.8")}']"
        end

        should "not label proxies or link to the IP lookup for regular users" do
          create(:user_event, user: @user3, ip_addr: "8.8.8.8")
          create(:ip_geolocation, ip_addr: "8.8.8.8", city: "Mountain View", country: "US", is_proxy: true)

          get_auth user_events_path, @user3
          assert_response :success
          assert_select "td.location-column", text: /Mountain View,\s+US/
          assert_select "td.ip-address-column a", count: 1, text: "8.8.8.8"

          get_auth user_user_events_path(@user3), @user3
          assert_response :success
          assert_select "#p-list-listing a", text: "Mountain View"
          assert_select "#p-list-listing a", text: "8.8.8.8"
          assert_select "#p-list-listing a", text: "Proxy", count: 0
          assert_select "#p-list-listing a[href='#{ip_address_path("8.8.8.8")}']", count: 0
        end

        should "leave out the location when the city isn't known" do
          create(:user_event, user: @user3, ip_addr: "8.8.8.8")
          create(:ip_geolocation, ip_addr: "8.8.8.8", city: nil, country: "US")

          get_auth user_events_path, @user3
          assert_response :success
          assert_select "td.location-column", text: ""

          get_auth user_user_events_path(@user3), @user3
          assert_response :success
          assert_select "#p-list-listing a", text: "8.8.8.8"
          assert_select "#p-list-listing a", text: "US", count: 0
        end

        should "show the subnet of IPv6 addresses" do
          create(:user_event, user: @user3, ip_addr: "2600:1700::1234")

          get_auth user_events_path, @user3
          assert_response :success
          assert_select "td.ip-address-column a[title='2600:1700::1234']", text: "2600:1700::/64"

          get_auth user_user_events_path(@user3), @user3
          assert_response :success
          assert_select "#p-list-listing a[title='2600:1700::1234']", text: "2600:1700::/64"
        end

        should "label Tor addresses" do
          create(:user_event, user: @user3, ip_addr: "2405:8100:8000::1")

          get_auth user_events_path(search: { user_id: @user3.id }), @mod, reauthenticate: true
          assert_response :success
          assert_select "td.location-column a", text: "Tor"
          assert_select "td.ip-address-column a", text: "Proxy"
          assert_select "td.ip-address-column a[title='2405:8100:8000::1']", text: "2405:8100:8000::/64"

          get_auth user_user_events_path(@user3), @mod, reauthenticate: true
          assert_response :success
          assert_select "#p-list-listing a", text: "Tor"
          assert_select "#p-list-listing a", text: "Proxy"
          assert_select "#p-list-listing a[title='2405:8100:8000::1']", text: "2405:8100:8000::/64"
        end

        should "be found when the Proxy label of an ordinary proxy is clicked" do
          event = create(:user_event, user: @user3, ip_addr: "8.8.8.8")
          create(:ip_geolocation, ip_addr: "8.8.8.8", is_proxy: true)
          get_auth user_events_path(mode: "table", search: { user_id: @user3.id }), @mod, reauthenticate: true
          get css_select("td.ip-address-column a").find { |link| link.text == "Proxy" }["href"]

          assert_response :success
          assert_select "tr[data-id='#{event.id}']", count: 1
        end

        should "link to other events with the same browser and OS" do
          event = create(:user_event, user: @user3, user_agent: "Mozilla/5.0 (X11; Linux x86_64; rv:128.0) Gecko/20100101 Firefox/128.0")
          create(:user_event, user: @user3, user_agent: "curl/7.61.1")

          get_auth user_events_path(search: { user_id: @user3.id }), @mod, reauthenticate: true
          assert_response :success
          browser_link = css_select("td.browser-column a").find { |a| a.text == "Firefox 128" }
          os_link = css_select("td.os-column a").find { |a| a.text == "Linux x86_64" }

          get browser_link["href"]
          assert_select "tbody tr", count: 1
          assert_select "tr[data-id='#{event.id}']"

          get os_link["href"]
          assert_select "tbody tr", count: 1
          assert_select "tr[data-id='#{event.id}']"
        end

        should "not show a browser or OS in list mode when the user agent is blank" do
          create(:user_event, user: @user3, user_agent: "")
          get_auth user_user_events_path(@user3), @mod, reauthenticate: true

          assert_response :success
          assert_select "#p-list-listing a[title='']", count: 0
          assert_select "#p-list-listing a", text: "»", count: 1
        end
      end

      context "for users who share an IP or session with other users" do
        setup do
          @user3 = create(:user)
          @shared_event = create(:user_event, user: @user3, ip_addr: "8.8.8.8")
          @geolocation = create(:ip_geolocation, ip_addr: "8.8.8.8", city: "Mountain View", country: "US")
        end

        should "show moderators the accounts that share an IP" do
          sockpuppet = create(:banned_user)
          create(:user_event, user: sockpuppet, ip_addr: "8.8.8.9")
          create(:ip_geolocation, ip_addr: "8.8.8.9", city: "Los Angeles", country: "US")

          get_auth user_user_events_path(@user3, mode: "table"), create(:moderator_user), reauthenticate: true

          assert_response :success
          assert_select "strong", text: "Other Accounts"
          assert_select "a.user-banned-color[data-user-id='#{sockpuppet.id}']"
          assert_select "a[href='#{user_events_path(search: { ip_addr: "8.8.8.0/24" })}']", text: "8.8.8.0/24"
          assert_select "a", text: "Los Angeles, US"
          assert_select "p.fineprint", text: /Accounts with the same IP may not be the same user/
        end

        should "not show a location for shared IPs without one" do
          sockpuppet = create(:user)
          create(:user_event, user: sockpuppet, ip_addr: "8.8.8.9")

          get_auth user_user_events_path(@user3, mode: "table"), create(:moderator_user), reauthenticate: true

          assert_response :success
          assert_select ".chip-primary-bg a[data-user-id='#{sockpuppet.id}']"
          assert_select ".chip-secondary-bg a", count: 1, text: "8.8.8.0/24"
        end

        should "not warn that users may be different when they share a session" do
          sockpuppet = create(:banned_user)
          create(:user_event, user: sockpuppet, session_id: @shared_event.session_id)

          get_auth user_user_events_path(@user3, mode: "table"), create(:moderator_user), reauthenticate: true

          assert_response :success
          assert_select "a.user-banned-color[data-user-id='#{sockpuppet.id}']"
          assert_select "a[href='#{user_events_path(search: { session_id: @shared_event.session_id })}']", text: @shared_event.session_id.first(7)
          assert_select "p.fineprint", text: /Accounts with the same IP/, count: 0
        end

        should "leave out accounts that only share a proxy" do
          @geolocation.update!(is_proxy: true)
          other_user = create(:user)
          create(:user_event, user: other_user, ip_addr: "8.8.8.9")
          get_auth user_user_events_path(@user3, mode: "table"), create(:moderator_user), reauthenticate: true

          assert_response :success
          assert_select ".chip-primary-bg a[data-user-id='#{other_user.id}']", count: 0
        end

        should "not show other accounts to the user" do
          create(:user_event, user: create(:user), ip_addr: "8.8.8.8")
          get_auth user_user_events_path(@user3, mode: "table"), @user3

          assert_response :success
          assert_select "h1", text: "Account History: #{@user3.name}"
          assert_select "strong", text: "Other Accounts", count: 0
        end
      end

      should "not show mods events by users of the same or higher level" do
        @mod = create(:moderator_user)
        create(:user_event, user: create(:moderator_user), category: :login)
        create(:user_event, user: create(:admin_user), category: :login)

        get_auth user_events_path, @mod, as: :json, reauthenticate: true

        assert_response :success
        assert_equal([@user.id, @user2.id, @mod.id].sort, response.parsed_body.pluck("user_id").uniq.sort)
      end

      should "not show admins events by a superadmin" do
        @superadmin = create(:superadmin_user)
        create(:user_event, user: @superadmin, category: :login)

        get_auth user_events_path, create(:admin_user), as: :json, reauthenticate: true

        assert_response :success
        assert_not_includes(response.parsed_body.pluck("user_id"), @superadmin.id)
      end

      should "not show mods higher-level users in the list of sockpuppet accounts" do
        @mod = create(:moderator_user)
        @admin = create(:admin_user, name: "sockpuppet_admin")
        @user3 = create(:user, name: "sockpuppet_user")
        session_id = @user.user_events.first.session_id
        create(:user_event, user: @admin, category: :login, session_id: session_id)
        create(:user_event, user: @user3, category: :login, session_id: session_id)

        get_auth user_events_path(user_id: @user.id, mode: "table"), @mod, reauthenticate: true

        assert_response :success
        assert_match(/sockpuppet_user/, response.body)
        assert_no_match(/sockpuppet_admin/, response.body)
      end

      should "not let regular users search by session or browser" do
        event, other_event = @user.user_events.first(2)

        get_auth user_events_path(search: { session_id: event.session_id }), @user, as: :json
        assert_includes(response.parsed_body.pluck("id"), other_event.id)

        get_auth user_events_path(search: { user_agent_ilike: "nonexistent*" }), @user, as: :json
        assert_includes(response.parsed_body.pluck("id"), event.id)
      end

      should "not show regular users the IP lookup for their own events" do
        event = @user.user_events.first
        create(:ip_geolocation, ip_addr: event.ip_addr, ip_type: "vpn", operator: "NordVPN", response: { "hostname" => "host.example.com" })

        get_auth user_events_path(only: "id,ip_geolocation"), @user, as: :json
        assert_response :success
        assert_equal([{ "id" => event.id }], response.parsed_body.select { it["id"] == event.id })

        get_auth user_events_path(search: { ip_geolocation: { ip_type: "vpn" }}), @user, as: :json
        assert_equal([], response.parsed_body)

        get_auth user_events_path(search: { ip_geolocation: { operator: "NordVPN" }}), @user, as: :json
        assert_equal([], response.parsed_body)
      end

      should "let moderators search by session and browser" do
        @mod = create(:moderator_user)
        event = @user.user_events.first

        get_auth user_events_path(search: { session_id: event.session_id }), @mod, as: :json, reauthenticate: true
        assert_equal([event.id], response.parsed_body.pluck("id"))

        get_auth user_events_path(search: { user_agent_ilike: "nonexistent*" }), @mod, as: :json, reauthenticate: true
        assert_equal([], response.parsed_body)

        get_auth user_events_path(search: { session_id_like: "*" }), @mod, as: :json, reauthenticate: true
        assert_response 422
      end

      should "let moderators search for text anywhere in the user agent" do
        mod = create(:moderator_user)
        windows = create(:user_event, user: create(:user), user_agent: "Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:128.0) Gecko/20100101 Firefox/128.0")
        linux = create(:user_event, user: windows.user, user_agent: "Mozilla/5.0 (X11; Linux x86_64; rv:128.0) Gecko/20100101 Firefox/128.0")

        get_auth user_events_path(search: { user_id: windows.user_id, user_agent_matches: "windows" }), mod, as: :json, reauthenticate: true
        assert_equal([windows.id], response.parsed_body.pluck("id"))

        get_auth user_events_path(search: { user_id: windows.user_id, user_agent_matches: "*linux*firefox*" }), mod, as: :json, reauthenticate: true
        assert_equal([linux.id], response.parsed_body.pluck("id"))

        get_auth user_events_path(search: { user_id: windows.user_id, user_agent_matches: "linux*" }), mod, as: :json, reauthenticate: true
        assert_equal([], response.parsed_body)

        get_auth user_events_path(search: { user_agent_matches: ["windows"] }), mod, as: :json, reauthenticate: true
        assert_response 422

        get_auth user_events_path(search: { user_agent_matches: "windows" }), windows.user, as: :json
        assert_includes(response.parsed_body.pluck("id"), linux.id)
      end

      should "only show the session and user agent search fields to moderators" do
        get_auth user_events_path(mode: "table"), @user
        assert_select "input#search_session_id", count: 0
        assert_select "input#search_user_agent_matches", count: 0

        get_auth user_events_path(mode: "table", search: { user_agent_matches: "Windows" }), create(:moderator_user), reauthenticate: true
        assert_select "input#search_session_id", count: 1
        assert_select "input#search_user_agent_matches[value='Windows']", count: 1
      end

      should "only show the session, browser, and proxy status to moderators" do
        user = create(:user)
        event = create(:user_event, user: user, user_agent: "Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:128.0) Gecko/20100101 Firefox/128.0")
        create(:ip_geolocation, ip_addr: event.ip_addr, is_proxy: true, city: "Tokyo", country: "JP")

        get_auth user_user_events_path(user), user
        assert_select "#p-list-listing a", text: event.ip_addr.to_s
        assert_select "#p-list-listing a", text: "Tokyo"
        assert_select "#p-list-listing a", text: "Proxy", count: 0
        assert_select "#p-list-listing a", text: "Firefox 128", count: 0
        assert_select "#p-list-listing a", text: event.session_id.first(7), count: 0
        assert_select "a[href=?]", ip_address_path(event.ip_addr), count: 0

        get_auth user_events_path(mode: "table"), user
        assert_select "tbody a", text: event.ip_addr.to_s
        assert_select "tbody a", text: "Tokyo"
        assert_select "tbody a", text: "Proxy", count: 0
        assert_select "tbody a", text: "Firefox 128", count: 0
        assert_select "tbody a", text: event.session_id.first(7), count: 0
        assert_select "a[href=?]", ip_address_path(event.ip_addr), count: 0

        get_auth user_user_events_path(user), create(:moderator_user), reauthenticate: true
        assert_select "#p-list-listing a", text: "Proxy"
        assert_select "#p-list-listing a", text: "Firefox 128"
        assert_select "#p-list-listing a", text: event.session_id.first(7)
        assert_select "a[href=?]", ip_address_path(event.ip_addr)
      end

      should "find the event when an OS is clicked in the list" do
        event = create(:user_event, user: @user, user_agent: "Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:128.0) Gecko/20100101 Firefox/128.0")
        mod = create(:moderator_user)

        get_auth user_user_events_path(@user), mod, reauthenticate: true
        link = css_select("#p-list-listing a").find { |a| a.text == "Windows 10" }

        get_auth link["href"], mod, reauthenticate: true
        assert_select "a", text: event.session_id.first(7)
      end

      should "search for the exact user agent when the » after the browser is clicked" do
        user_agent = "Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:128.0) Gecko/20100101 Firefox/128.0"
        event = create(:user_event, user: @user, user_agent: user_agent)
        other_event = create(:user_event, user: @user, user_agent: "#{user_agent} Grabber/7.5.1")
        mod = create(:moderator_user)

        get_auth user_events_path(mode: "table"), mod, reauthenticate: true
        link = css_select("tbody a").find { |a| a.text == "Firefox 128" }.next_element

        get_auth link["href"], mod, reauthenticate: true
        assert_select "input#search_user_agent_matches[value=?]", %{"#{user_agent}"}
        assert_select "tbody a", text: event.session_id.first(7), count: 1
        assert_select "tbody a", text: other_event.session_id.first(7), count: 0
      end

      should "find events without a user agent when searching for empty quotes" do
        empty_event = create(:user_event, user: @user, user_agent: "")
        missing_event = create(:user_event, user: @user, user_agent: nil)
        create(:user_event, user: @user, user_agent: "curl/8.0")

        get_auth user_events_path(search: { user_id: @user.id, user_agent_matches: '""' }), create(:moderator_user), as: :json, reauthenticate: true

        assert_response :success
        assert_equal([missing_event.id, empty_event.id], response.parsed_body.pluck("id"))
      end

      should "add to the current search when an IP address is clicked in the table, or replace it in the list" do
        event = create(:user_event, user: @user, category: :failed_login)
        subnet = event.ip_addr.subnet.to_s

        get_auth user_events_path(mode: "table", search: { category: "failed_login" }), @user
        link = css_select("tbody a").find { |a| a.text == event.ip_addr.to_s }
        assert_equal({ "category" => "failed_login", "ip_addr" => subnet }, Rack::Utils.parse_nested_query(URI(link["href"]).query)["search"])

        get_auth user_user_events_path(@user, search: { category: "failed_login" }), @user
        link = css_select("#p-list-listing a").find { |a| a.text == event.ip_addr.to_s }
        assert_equal({ "ip_addr" => subnet }, Rack::Utils.parse_nested_query(URI(link["href"]).query)["search"])
      end

      should "search for all proxies when the proxy label is clicked" do
        event = create(:user_event, user: @user)
        create(:ip_geolocation, ip_addr: event.ip_addr, is_proxy: true)

        get_auth user_events_path(mode: "table", search: { ip_addr: event.ip_addr.to_s }), create(:moderator_user), reauthenticate: true
        assert_response :success

        link = css_select("#c-user-events a").find { |a| a.text == "Proxy" }
        assert_equal({ "ip_geolocation" => { "is_proxy" => "true" }}, Rack::Utils.parse_nested_query(URI(link["href"]).query)["search"])
      end

      should "show events with unknown categories" do
        event = create(:user_event, user: @user)
        UserEvent.where(id: event.id).update_all("category = 9999") # rubocop:disable Rails/SkipsModelValidations -- Rails cannot assign unknown categories

        get_auth user_events_path(mode: "table"), @user
        assert_response :success
        assert_select "tbody a", text: "Unknown 9999"

        get_auth user_user_events_path(@user), @user
        assert_response :success
        assert_select "#p-list-listing a", text: "Unknown 9999"
      end

      should "show users their own events" do
        get_auth user_events_path, @user

        assert_response :success
        assert_select "tbody tr", count: @user.user_events.count
      end

      should "not show users events belonging to other users" do
        get_auth user_events_path(search: { user_id: @user.id }), @user2

        assert_response :success
        assert_select "tbody tr", count: 0
      end

      should "not show anonymous users any events" do
        get user_events_path

        assert_response :success
        assert_select "tbody tr", count: 0
      end

      should "return a 422 error for malformed location filters" do
        mod = create(:moderator_user)

        get_auth user_events_path(search: { ip_geolocation: "foo" }), mod, reauthenticate: true
        assert_response 422

        get_auth user_events_path(search: { ip_geolocation: { is_proxy: ["x"] }}), mod, reauthenticate: true
        assert_response 422

        get_auth user_events_path(search: { ip_geolocation: { is_proxy: "true" }}), mod, reauthenticate: true
        assert_response :success
      end
    end
  end
end
