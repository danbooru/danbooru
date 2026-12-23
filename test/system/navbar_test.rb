require "application_system_test_case"

class NavbarSystemTest < ApplicationSystemTestCase
  run_in :chromium, :firefox, :webkit, viewport: { width: 1280, height: 400 }

  context "The navbar" do
    should "not be cut off when the page is taller than the window" do
      visit keyboard_shortcuts_path

      assert page.evaluate_script("document.body.scrollHeight > window.innerHeight"), "The page isn't taller than the window"
      assert_equal page.evaluate_script("document.querySelector('#top').scrollHeight"), page.evaluate_script("document.querySelector('#top').clientHeight")
    end
  end
end

class NavbarMobileSystemTest < ApplicationSystemTestCase
  run_in :chromium, **MOBILE

  context "The navbar on mobile" do
    should "show and hide the menu when the menu button is tapped" do
      visit keyboard_shortcuts_path
      assert_hidden "#main-menu"

      find("#top a.mobile-only").click
      assert_visible "#main-menu a", text: "Posts"

      find("#top a.mobile-only").click
      assert_hidden "#main-menu"
    end
  end
end
