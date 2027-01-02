require "test_helper"

class SettingsControllerTest < ActionDispatch::IntegrationTest
  context "The settings controller" do
    setup do
      @user = create(:user)
    end

    context "show action" do
      should "render" do
        get_auth settings_path, @user

        assert_response :success
        assert_equal("no-store", response.headers["Cache-Control"])
        assert_select "#page h1", "Settings"
        assert_select "form[action='/settings?tab=basic'] #user_per_page"
        assert_select "form[action='/settings?tab=advanced'] #user_favorite_tags"
      end

      should "open the tab in the URL" do
        get_auth settings_path(tab: "advanced"), @user

        assert_response :success
        assert_select "a.tab.advanced-tab.active-tab[href='/settings?tab=advanced']"
        assert_select ".tab-panel.advanced-tab.active-tab"
      end

      should "show the configured sample width in the default image size option" do
        Danbooru.config.stubs(:large_image_width).returns(1000)
        get_auth settings_path, @user

        assert_response :success
        assert_select "select#user_default_image_size option[value=large]", text: "1000px"
      end

      should "link to the API keys and 2FA settings" do
        user = create(:user_with_2fa)
        get_auth settings_path, user

        assert_response :success
        assert_select "a[href='#{api_keys_path}']", text: "View"
        assert_select "a[href='#{login_sessions_path}']", text: "View"
        assert_select "a[href='#{edit_user_totp_path(user)}']", text: "Manage"
      end

      should "show the user's name" do
        get_auth settings_path, @user

        assert_response :success
        assert_select "#basic-settings-section div", text: @user.name
        assert_select "a[href=?]", change_name_user_path(@user), text: "Change"
      end

      should "link to the add email page when the user doesn't have an email address" do
        get_auth settings_path, @user

        assert_response :success
        assert_select "a[href=?]", edit_user_email_path(@user), text: "Add"
        assert_select "a[href=?]", verify_user_email_path(@user), count: 0
      end

      should "show the user's verified email address" do
        create(:email_address, user: @user, address: "test@example.com", is_verified: true)
        get_auth settings_path, @user

        assert_response :success
        assert_select "#basic-settings-section div", text: "test@example.com"
        assert_select "a[href=?]", edit_user_email_path(@user), text: "Change"
        assert_select "a[href=?]", verify_user_email_path(@user), count: 0
        assert_select "#basic-settings-section span", text: "Unverified", count: 0
      end

      should "show that an unverified email address is unverified and link to the verification page" do
        create(:email_address, user: @user, address: "test@example.com", is_verified: false)
        get_auth settings_path, @user

        assert_response :success
        assert_select "a[href=?]", edit_user_email_path(@user), text: "Change"
        assert_select "a[href=?]", verify_user_email_path(@user), text: "Verify"
        assert_select "#basic-settings-section span", text: "Unverified"
      end

      should "tell the user to change an undeliverable email address instead of verifying it" do
        create(:email_address, user: @user, address: "test@example.com", is_verified: false, is_deliverable: false)
        get_auth settings_path, @user

        assert_response :success
        assert_select "#basic-settings-section .fineprint", text: "We can't send email to this address. Change it to get site notifications."
        assert_select "a[href=?]", edit_user_email_path(@user), text: "Change"
        assert_select "a[href=?]", verify_user_email_path(@user), count: 0
      end

      should "not link to the change email page for banned users" do
        user = create(:banned_user)
        create(:email_address, user: user, address: "test@example.com")
        get_auth settings_path, user

        assert_response :success
        assert_includes response.body, "test@example.com"
        assert_select "a[href=?]", edit_user_email_path(user), count: 0
      end

      should "not link to the add email page for banned users" do
        user = create(:banned_user)
        get_auth settings_path, user

        assert_response :success
        assert_select "a[href=?]", edit_user_email_path(user), count: 0
      end

      should "warn members who still have private favorites that they can't re-enable them" do
        user = create(:gold_user, enable_private_favorites: true)
        user.update!(level: User::Levels::MEMBER)
        get_auth settings_path, user

        assert_response :success
        assert_select "#user_enable_private_favorites[checked]"
        assert_select ".user_enable_private_favorites", text: /if you disable this, you can't re-enable it without upgrading to a Gold account/
      end

      should "show the beta features in the Beta tab" do
        stub_const(BetaFeature, :FEATURES, [BetaFeature.new(name: "test_feature", label: "Test feature", description: "A feature for testing.", released_to: "production")]) do
          cookies[:beta_feature_test_feature] = "true"
          get_auth settings_path, @user

          assert_response :success
          assert_select "a.tab.beta-tab", text: "Beta"
          assert_select "input[type=checkbox][data-beta-feature='test_feature'][checked]"
        end
      end

      should "not show the Beta tab when there aren't any beta features" do
        stub_const(BetaFeature, :FEATURES, []) do
          get_auth settings_path, @user

          assert_response :success
          assert_select ".beta-tab", count: 0
        end
      end

      should "not show beta features that aren't released to this site" do
        BetaFeature.stubs(:release_stage).returns("production")
        stub_const(BetaFeature, :FEATURES, [BetaFeature.new(name: "test_feature", label: "Test feature", description: "A feature for testing.", released_to: "testbooru")]) do
          get_auth settings_path, @user

          assert_response :success
          assert_select ".beta-tab", count: 0
          assert_select "input[data-beta-feature]", count: 0
        end
      end

      should "allow a superadmin to view another user's settings" do
        get_auth user_settings_path(@user, tab: "advanced"), create(:superadmin_user)

        assert_response :success
        assert_equal("no-store", response.headers["Cache-Control"])
        assert_select "a.tab.advanced-tab.active-tab[href='#{user_settings_path(@user, tab: "advanced")}']"
        assert_select "form[action='#{user_path(@user)}'] #user_favorite_tags"
      end

      should "not show the email address when a superadmin views another user's settings" do
        create(:email_address, user: @user, address: "test@example.com")
        get_auth user_settings_path(@user), create(:superadmin_user)

        assert_response :success
        assert_not_includes response.body, "test@example.com"
        assert_select "a[href=?]", edit_user_email_path(@user), count: 0
      end

      should "not show the Update buttons when a superadmin views another user's settings" do
        get_auth user_settings_path(@user), create(:superadmin_user)

        assert_response :success
        assert_select ".tab-panel [type=submit]", count: 0
      end

      should "not show the Security tab when a superadmin views another user's settings" do
        get_auth user_settings_path(@user, tab: "security"), create(:superadmin_user)

        assert_response :success
        assert_select ".security-tab", count: 0
        assert_select ".tab-panel.basic-tab.active-tab"
      end

      should "not show the Beta tab when a superadmin views another user's settings" do
        stub_const(BetaFeature, :FEATURES, [BetaFeature.new(name: "test_feature", label: "Test feature", description: "A feature for testing.", released_to: "production")]) do
          get_auth user_settings_path(@user), create(:superadmin_user)

          assert_response :success
          assert_select ".beta-tab", count: 0
          assert_select "input[data-beta-feature]", count: 0
        end
      end

      should "not allow a user to view another user's settings" do
        get_auth user_settings_path(@user), create(:admin_user)
        assert_response 403
      end

      should "not allow anonymous users to view another user's settings" do
        get user_settings_path(@user)
        assert_response 403
      end

      should "return the user's settings as JSON" do
        get_auth settings_path, @user, as: :json

        assert_response :success
        assert_equal(@user.id, response.parsed_body["id"])
        assert_equal(@user.per_page, response.parsed_body["per_page"])
      end

      should "not mark any link in the navbar as the current page" do
        get_auth settings_path, @user
        assert_select "#nav a.current", count: 0
      end

      should "redirect anonymous users to the sign in page" do
        get settings_path
        assert_redirected_to login_path(url: "/settings")
      end

      should "keep the tab when redirecting anonymous users to the sign in page" do
        get settings_path(tab: "advanced")
        assert_redirected_to login_path(url: "/settings?tab=advanced")

        get settings_path(tab: ["advanced"])
        assert_redirected_to login_path(url: "/settings")
      end
    end

    context "update action" do
      should "update the current user's settings" do
        put_auth settings_path, @user, params: { user: { favorite_tags: "xyz" }}

        assert_redirected_to settings_path
        assert_equal("xyz", @user.reload.favorite_tags)
      end

      should "redirect back to the tab after saving" do
        put_auth settings_path(tab: "advanced"), @user, params: { user: { favorite_tags: "xyz" }}

        assert_redirected_to settings_path(tab: "advanced")
        assert_equal("xyz", @user.reload.favorite_tags)
      end

      should "not change the settings on the other tab" do
        user = create(:user, enable_safe_mode: true, show_deleted_posts: true, disable_post_tooltips: true, favorite_tags: "xyz")

        get_auth settings_path, user
        basic_fields = css_select("form[action='/settings?tab=basic'] [name^='user[']").pluck("name").uniq
        advanced_fields = css_select("form[action='/settings?tab=advanced'] [name^='user[']").pluck("name").uniq
        assert_includes(basic_fields, "user[enable_safe_mode]")
        assert_includes(advanced_fields, "user[show_deleted_posts]")
        assert_equal([], basic_fields & advanced_fields)

        put_auth settings_path(tab: "basic"), user, params: { user: { enable_safe_mode: "0", per_page: "50" }}

        assert_redirected_to settings_path(tab: "basic")
        assert_equal(false, user.reload.enable_safe_mode)
        assert_equal(50, user.per_page)
        assert_equal(true, user.show_deleted_posts)
        assert_equal(true, user.disable_post_tooltips)
        assert_equal("xyz", user.favorite_tags)
      end

      should "save the settings of a user whose password was in a data breach" do
        user = create(:user, password: "password")
        Danbooru.config.stubs(:pwned_passwords_enabled?).returns(true)
        stub_request(:get, "https://api.pwnedpasswords.com/range/5BAA6").to_return(body: "1E4C9B93F3F0682250B6CF8331B7EE68FD8:1")

        put_auth settings_path, user, params: { user: { per_page: 42 }}

        assert_redirected_to settings_path
        assert_equal(42, user.reload.per_page)
      end

      should "show the error on the same tab and keep the input when the settings are invalid" do
        put_auth settings_path(tab: "advanced"), @user, params: { user: { favorite_tags: "tag " * 1001 }}

        assert_response :success
        assert_select ".notice-error", count: 1
        assert_select ".tab-panel.advanced-tab.active-tab .notice-error", text: /Favorite tags can't have more than 1000 favorite tags/
        assert_select ".tab-panel.advanced-tab textarea[name='user[favorite_tags]']", text: /tag tag/
        assert_select "a.tab.basic-tab[href='/settings?tab=basic']"
        assert_equal("", @user.reload.favorite_tags.to_s)
      end

      should "not show the unsaved settings after a failed save" do
        put_auth settings_path(tab: "advanced"), @user, params: { user: { theme: "dark", custom_style: "body { color: red; }", favorite_tags: "tag " * 1001 }}

        assert_select "body[data-current-user-theme='auto']"
        assert_select "link[href*=custom_style]", count: 0
        assert_select "textarea[name='user[custom_style]']", text: /color: red/
        assert_select "#invalid-name-notice", count: 0
        assert_equal("auto", @user.reload.theme)
      end

      should "ignore the tab when it isn't a string" do
        put_auth settings_path(tab: { x: "advanced" }), @user, params: { user: { favorite_tags: "xyz" }}

        assert_redirected_to settings_path
        assert_equal("xyz", @user.reload.favorite_tags)
      end

      should "update the settings through the API" do
        put_auth settings_path, @user, params: { user: { favorite_tags: "xyz" }}, as: :json

        assert_response 204
        assert_equal("xyz", @user.reload.favorite_tags)
      end

      should "return the errors when the settings are invalid in the API" do
        put_auth settings_path, @user, params: { user: { favorite_tags: "tag " * 1001 }}, as: :json

        assert_response 422
        assert_equal(["can't have more than 1000 favorite tags"], response.parsed_body.dig("errors", "favorite_tags"))
      end

      should "not change a setting that isn't true or false" do
        @user.update!(enable_safe_mode: true)
        put_auth settings_path, @user, params: { user: { enable_safe_mode: "no" }}, as: :json

        assert_response 422
        assert_equal(["must be true or false"], response.parsed_body.dig("errors", "enable_safe_mode"))
        assert_equal(true, @user.reload.enable_safe_mode)
      end

      should "turn on a setting that's set to 'on'" do
        put_auth settings_path, @user, params: { user: { enable_safe_mode: "on" }}, as: :json

        assert_response 204
        assert_equal(true, @user.reload.enable_safe_mode)
      end

      should "allow banned users to update their settings" do
        user = create(:banned_user)
        put_auth settings_path, user, params: { user: { favorite_tags: "xyz" }}

        assert_redirected_to settings_path
        assert_equal("xyz", user.reload.favorite_tags)
      end

      should "allow restricted users to update their settings" do
        user = create(:restricted_user)
        put_auth settings_path, user, params: { user: { favorite_tags: "xyz" }}

        assert_redirected_to settings_path
        assert_equal("xyz", user.reload.favorite_tags)
      end

      should "not allow anonymous users to update settings" do
        put settings_path, params: { user: { per_page: 123 }}

        assert_response 403
      end

      should "not allow users to set attributes they can't change" do
        put_auth settings_path, @user, params: { user: { level: User::Levels::ADMIN }}

        assert_equal(User::Levels::MEMBER, @user.reload.level)
      end

      should "turn the checkboxes on the Basic tab on and off" do
        user = create(:user, enable_safe_mode: false, receive_email_notifications: false)

        put_auth settings_path(tab: "basic"), user, params: { user: { enable_safe_mode: "1", receive_email_notifications: "1" }}
        assert_equal(true, user.reload.enable_safe_mode)
        assert_equal(true, user.receive_email_notifications)

        get settings_path
        assert_select "#user_enable_safe_mode[checked]"
        assert_select "#user_receive_email_notifications[checked]"

        put_auth settings_path(tab: "basic"), user, params: { user: { enable_safe_mode: "0", receive_email_notifications: "0" }}
        assert_equal(false, user.reload.enable_safe_mode)
        assert_equal(false, user.receive_email_notifications)

        get settings_path
        assert_select "#user_enable_safe_mode:not([checked])"
        assert_select "#user_receive_email_notifications:not([checked])"
      end

      should "turn on the checkboxes on the Advanced tab" do
        user = create(:gold_user)

        put_auth settings_path(tab: "advanced"), user, params: { user: {
          show_deleted_posts: "1",
          show_deleted_children: "1",
          enable_private_favorites: "1",
          disable_tagged_filenames: "1",
          disable_mobile_gestures: "1",
          disable_post_tooltips: "1",
          enable_desktop_mode: "1",
        }}

        user.reload
        assert_equal(true, user.show_deleted_posts)
        assert_equal(true, user.show_deleted_children)
        assert_equal(true, user.enable_private_favorites)
        assert_equal(true, user.disable_tagged_filenames)
        assert_equal(true, user.disable_mobile_gestures)
        assert_equal(true, user.disable_post_tooltips)
        assert_equal(true, user.enable_desktop_mode)

        get settings_path
        assert_select "#user_show_deleted_posts[checked]"
        assert_select "#user_show_deleted_children[checked]"
        assert_select "#user_enable_private_favorites[checked]"
        assert_select "#user_disable_tagged_filenames[checked]"
        assert_select "#user_disable_mobile_gestures[checked]"
        assert_select "#user_disable_post_tooltips[checked]"
        assert_select "#user_enable_desktop_mode[checked]"
      end

      should "turn off the checkboxes on the Advanced tab" do
        user = create(:gold_user,
                      show_deleted_posts: true,
                      show_deleted_children: true,
                      enable_private_favorites: true,
                      disable_tagged_filenames: true,
                      disable_mobile_gestures: true,
                      disable_post_tooltips: true,
                      enable_desktop_mode: true)

        put_auth settings_path(tab: "advanced"), user, params: { user: {
          show_deleted_posts: "0",
          show_deleted_children: "0",
          enable_private_favorites: "0",
          disable_tagged_filenames: "0",
          disable_mobile_gestures: "0",
          disable_post_tooltips: "0",
          enable_desktop_mode: "0",
        }}

        user.reload
        assert_equal(false, user.show_deleted_posts)
        assert_equal(false, user.show_deleted_children)
        assert_equal(false, user.enable_private_favorites)
        assert_equal(false, user.disable_tagged_filenames)
        assert_equal(false, user.disable_mobile_gestures)
        assert_equal(false, user.disable_post_tooltips)
        assert_equal(false, user.enable_desktop_mode)

        get settings_path
        assert_select "#user_show_deleted_posts:not([checked])"
        assert_select "#user_show_deleted_children:not([checked])"
        assert_select "#user_enable_private_favorites:not([checked])"
        assert_select "#user_disable_tagged_filenames:not([checked])"
        assert_select "#user_disable_mobile_gestures:not([checked])"
        assert_select "#user_disable_post_tooltips:not([checked])"
        assert_select "#user_enable_desktop_mode:not([checked])"
      end
    end
  end
end
