require "application_system_test_case"

class PopupMenuSystemTest < ApplicationSystemTestCase
  run_in :chromium, **MOBILE

  # @rbs selector: String -- the CSS selector of the element to touch.
  # @rbs dy: Integer -- how far to drag the finger up or down. 0 taps the element.
  def press(selector, dy: 0)
    x, y = page.evaluate_script(<<~JS)
      (() => {
        const rect = document.querySelector(#{selector.to_json}).getBoundingClientRect();
        return [Math.round(rect.x + rect.width / 2), Math.round(rect.y + rect.height / 2)];
      })()
    JS

    page.driver.with_playwright_page do |playwright_page|
      cdp = playwright_page.context.new_cdp_session(playwright_page)
      cdp.send_message("Input.dispatchTouchEvent", params: { type: "touchStart", touchPoints: [{ x: x, y: y }] })
      (1..5).each do |step|
        sleep 0.02
        cdp.send_message("Input.dispatchTouchEvent", params: { type: "touchMove", touchPoints: [{ x: x, y: y + (dy * step / 5) }] }) if dy != 0
      end
      cdp.send_message("Input.dispatchTouchEvent", params: { type: "touchEnd", touchPoints: [] })
    end
  end

  context "On the tags index page" do
    setup do
      create(:tag)
      visit tags_path
    end

    should "open the menu when tapping the menu button" do
      press("a.popup-menu-button")
      assert_selector ".tippy-box", text: "Tag history"
    end

    should "close the menu when tapping the menu button again" do
      press("a.popup-menu-button")
      assert_selector ".tippy-box", text: "Tag history"

      press("a.popup-menu-button")
      assert_no_selector ".tippy-box"
    end

    should "not open the menu when scrolling the page with a swipe that starts on the menu button" do
      press("a.popup-menu-button", dy: -300)
      sleep 0.5
      assert_no_selector ".tippy-box"
    end
  end
end
