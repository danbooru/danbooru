require "application_system_test_case"

class UserSettingsSystemTest < ApplicationSystemTestCase
  run_in :chromium, :firefox, :webkit

  context "The settings page" do
    setup do
      @user = create(:user, theme: "light")
      fast_signin @user
      visit settings_path
    end

    should "set the current theme when the theme setting is changed" do
      find("label[for='user_theme_light']").click
      assert_selector "body[data-current-user-theme='light']"

      find("label[for='user_theme_dark']").click
      assert_selector "body[data-current-user-theme='dark']"

      find("label[for='user_theme_auto']").click
      assert_selector "body[data-current-user-theme='light']"
    end

    should "open the tab named in the URL" do
      visit settings_path(tab: "advanced")

      assert_selector "a.advanced-tab.active-tab"
      assert_selector ".tab-panel.advanced-tab.active-tab"
      assert_no_selector ".tab-panel.basic-tab.active-tab"
    end

    should "put the tab in the URL when a tab is clicked" do
      find("a.security-tab").click

      assert_selector ".tab-panel.security-tab.active-tab"
      assert_current_path settings_path(tab: "security")
    end

    should "open a tab in a new browser tab when it's ctrl+clicked" do
      window = window_opened_by { find("a.advanced-tab").click(:control) }
      within_window(window) do
        assert_current_path settings_path(tab: "advanced")
        assert_selector ".tab-panel.advanced-tab.active-tab"
      end

      assert_current_path settings_path
      assert_selector ".tab-panel.basic-tab.active-tab"
    end

    should "stay on the same tab after saving the settings" do
      find("a.advanced-tab").click
      within(".tab-panel.advanced-tab") { click_button "Update" }

      assert_selector "#notice", text: "Settings updated"
      assert_selector ".tab-panel.advanced-tab.active-tab"
    end

    should "show the error on the same tab and keep /settings in the URL when the settings are invalid" do
      visit settings_path(tab: "advanced")
      fill_in "Frequent tags", with: "tag " * 1001
      within(".tab-panel.advanced-tab") { click_button "Update" }

      assert_selector ".tab-panel.advanced-tab.active-tab .notice-error", text: "Favorite tags can't have more than 1000 favorite tags"
      assert_current_path settings_path(tab: "advanced")

      fill_in "Frequent tags", with: "tag"
      within(".tab-panel.advanced-tab") { click_button "Update" }

      assert_selector "#notice", text: "Settings updated"
      assert_selector ".tab-panel.advanced-tab.active-tab"
      assert_current_path settings_path(tab: "advanced")
    end

    should "enable and disable a beta feature in the Beta tab" do
      stub_const(BetaFeature, :FEATURES, [BetaFeature.new(name: "test_feature", label: "Test feature", description: "A feature for testing.", released_to: "production")]) do
        visit settings_path

        find("a.beta-tab").click
        find("input[data-beta-feature='test_feature']").click
        assert_selector "#notice", text: "Settings updated"
        visit settings_path
        assert_selector "body[data-beta-features='test_feature']"

        find("a.beta-tab").click
        find("input[data-beta-feature='test_feature']").click
        assert_selector "#notice", text: "Settings updated"
        visit settings_path
        assert_selector "body[data-beta-features='']"
      end
    end
  end
end
