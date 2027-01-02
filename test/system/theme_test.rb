require "application_system_test_case"

class ThemeSystemTest < ApplicationSystemTestCase
  run_in :chromium, :firefox, :webkit

  def emulate_color_scheme(color_scheme)
    page.driver.with_playwright_page { |playwright_page| playwright_page.emulate_media(colorScheme: color_scheme) }
  end

  context "The auto theme" do
    should "follow the system's color scheme" do
      emulate_color_scheme("light")
      visit keyboard_shortcuts_path
      assert_selector "body[data-current-user-theme='light']"

      emulate_color_scheme("dark")
      assert_selector "body[data-current-user-theme='dark']"
    end

    should "use the Christmas themes from December 24 to 25" do
      Danbooru.config.stubs(:enable_easter_eggs?).returns(true)
      emulate_color_scheme("light")

      travel_to(Time.zone.local(2022, 12, 23, 12))
      visit keyboard_shortcuts_path
      assert_selector "body[data-current-user-theme='light']"

      travel_to(Time.zone.local(2022, 12, 24, 12))
      visit keyboard_shortcuts_path
      assert_selector "body[data-current-user-theme='candy_cane']"

      emulate_color_scheme("dark")
      assert_selector "body[data-current-user-theme='christmas_night']"

      travel_to(Time.zone.local(2022, 12, 25, 12))
      visit keyboard_shortcuts_path
      assert_selector "body[data-current-user-theme='christmas_night']"

      travel_to(Time.zone.local(2022, 12, 26, 12))
      visit keyboard_shortcuts_path
      assert_selector "body[data-current-user-theme='dark']"
    end
  end
end
