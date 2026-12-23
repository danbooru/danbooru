require "application_system_test_case"

class NavbarSystemTest < ApplicationSystemTestCase
  run_in :chromium, :firefox, :webkit, viewport: { width: 1280, height: 400 }

  context "The navbar" do
    should "not be cut off when the page is taller than the window" do
      visit keyboard_shortcuts_path

      assert page.evaluate_script("document.body.scrollHeight > window.innerHeight"), "The page isn't taller than the window"
      assert_equal page.evaluate_script("document.querySelector('#top').scrollHeight"), page.evaluate_script("document.querySelector('#top').clientHeight")
    end

    should "not be scrollable while it's snowing" do
      fast_signin create(:user, theme: "candy_cane")
      visit keyboard_shortcuts_path

      scroll_top = page.evaluate_script(<<~JS)
        (() => {
          const navbar = document.querySelector("#top");
          navbar.getAnimations({ subtree: true }).forEach(animation => animation.currentTime = 8000);
          navbar.scrollTop = 50;
          return navbar.scrollTop;
        })()
      JS

      assert_equal 0, scroll_top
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

    should "keep the menu button on the screen when the site name is too long to fit on one line" do
      Danbooru.config.stubs(:app_name).returns("Danb-HOHOHO-ru")
      page.driver.with_playwright_page { |playwright_page| playwright_page.viewport_size = { width: 280, height: 653 } }
      visit keyboard_shortcuts_path

      assert_operator page.evaluate_script("document.querySelector('#top a.mobile-only').getBoundingClientRect().right"), :<=, 280
      find("#top a.mobile-only").click
      assert_visible "#main-menu a", text: "Posts"
    end
  end
end
