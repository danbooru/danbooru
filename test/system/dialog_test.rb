require "application_system_test_case"

# Tests for dialogs (`Dialog` in dialog.js and DialogComponent), using the flag dialog on the post page.
module DialogTestHelper
  # Open the flag dialog on the current post page. On phones, the Flag link is covered by the post, so click it with
  # Javascript.
  def open_flag_dialog
    find_link("Flag", visible: :all).execute_script("this.click()")
    assert_selector "dialog .dialog-title", text: "Flag post ##{@post.id}"
  end

  # @rbs return: Hash[untyped, untyped] -- the dialog's position and size on the screen, with the keys "x", "y",
  #   "width", and "height".
  def dialog_box(selector = "dialog")
    find(selector).with_playwright_element_handle(&:bounding_box)
  end

  # Count the XHR requests made from now on. Read the count with `requests`.
  def count_requests
    page.execute_script(<<~JS)
      window.requests = 0;
      if (!window._countingRequests) {
        window._countingRequests = true;
        const send = XMLHttpRequest.prototype.send;
        XMLHttpRequest.prototype.send = function(...args) {
          window.requests++;
          return send.apply(this, args);
        };
      }
    JS
  end

  # The number of requests made since `count_requests` was called.
  def requests #: Integer
    page.evaluate_script("window.requests")
  end
end

class DialogSystemTest < ApplicationSystemTestCase
  run_in :chromium, :firefox, :webkit

  include DialogTestHelper

  # Drag the element matching the CSS selector by (dx, dy) pixels with the mouse, starting from its center.
  def mouse_drag(selector, dx:, dy:)
    box = dialog_box(selector)
    x = box["x"] + (box["width"] / 2)
    y = box["y"] + (box["height"] / 2)

    page.driver.with_playwright_page do |playwright_page|
      playwright_page.mouse.move(x, y)
      playwright_page.mouse.down
      playwright_page.mouse.move(x + dx, y + dy, steps: 5)
      playwright_page.mouse.up
    end
  end

  context "A dialog" do
    setup do
      @user = create(:user, created_at: 1.month.ago)
      @post = create(:post)
      fast_signin @user
      visit post_path(@post)
      assert_selector "[data-shortcut][title^='Shortcut is']", visible: :all # Wait for the shortcuts to be bound.
    end

    should "focus the first field when it opens" do
      open_flag_dialog

      assert_equal "post_flag_reason", page.evaluate_script("document.activeElement.id")
    end

    should "put the cursor at the end of a field that's already filled in when it opens" do
      create(:post_flag, post: @post, creator: @user, reason: "bad post")
      visit post_path(@post)
      click_link "edit"

      assert_selector "dialog .dialog-title", text: "Edit flag on post ##{@post.id}"
      assert_equal ["post_flag_reason", 8], page.evaluate_script("[document.activeElement.id, document.activeElement.selectionStart]")
    end

    should "close when the close button is clicked" do
      open_flag_dialog
      find("dialog .dialog-close-button").click

      assert_no_selector "dialog"
    end

    should "close when Escape is pressed" do
      open_flag_dialog
      send_global_key("Escape")

      assert_no_selector "dialog"
    end

    should "close when Escape is pressed after clicking the title bar" do
      open_flag_dialog
      find("#tags").click
      find("dialog .dialog-title").click
      send_global_key("Escape")

      assert_no_selector "dialog"
    end

    should "close without submitting the form when the cancel button is clicked" do
      open_flag_dialog
      fill_in "post_flag_reason", with: "bad post"
      within("dialog") { click_button "Cancel" }

      assert_no_selector "dialog"
      assert_equal 0, @post.flags.count
    end

    should "close when the form is submitted" do
      open_flag_dialog
      fill_in "post_flag_reason", with: "bad post"
      within("dialog") { click_button "Flag" }

      assert_no_selector "dialog"
      assert_text "This post was flagged and is pending approval"
      assert_equal "bad post", @post.flags.last&.reason
    end

    should "not submit the form when Enter is pressed in a text field, but submit it with Ctrl+Enter" do
      open_flag_dialog
      find_field("post_flag_reason").send_keys("bad post", :enter)

      assert_selector "dialog"
      assert_equal 0, @post.flags.count

      find_field("post_flag_reason").send_keys([:control, :enter])

      assert_text "This post was flagged and is pending approval"
      assert_equal "bad post", @post.flags.last&.reason
    end

    should "load it again when its link is clicked after it's closed" do
      open_flag_dialog
      send_global_key("Escape")
      assert_no_selector "dialog"

      count_requests
      open_flag_dialog

      assert_selector "dialog", count: 1
      assert_equal 1, requests
    end

    should "bring it to the front without loading it again when its link is clicked while it's open" do
      open_flag_dialog
      fill_in "post_flag_reason", with: "bad post"
      count_requests
      click_link "Flag"

      assert_selector "dialog", count: 1
      assert_field "post_flag_reason", with: "bad post"
      assert_equal "post_flag_reason", page.evaluate_script("document.activeElement.id")
      assert_equal 0, requests
    end

    should "only send one request when its link is clicked repeatedly while loading" do
      count_requests
      click_link "Flag"
      click_link "Flag"
      click_link "Flag"

      assert_selector "dialog", count: 1
      assert_equal 1, requests
    end

    should "show an error notice when loading a dialog fails" do
      stub_browser_request("**/post_flags/new*", status: 500, contentType: "text/html", body: "Server error")

      click_link "Flag"
      assert_notice "Error loading the flag dialog."
      assert_no_selector "dialog"
    end

    should "time out and show an error notice when loading a dialog hangs" do
      page.execute_script("Danbooru.Dialog.LOAD_TIMEOUT = 100")

      # Make the server slower than the timeout. Don't hang the request in the browser with `stub_browser_request`,
      # because WebKit doesn't start the timeout until Playwright lets the request through.
      post_flag = build(:post_flag, post: @post)
      PostFlag.stubs(:new).with { sleep 1 }.returns(post_flag)

      click_link "Flag"
      assert_notice "Error loading the flag dialog."
      assert_no_selector "dialog"

      PostFlag.unstub(:new)
      page.execute_script("Danbooru.Dialog.LOAD_TIMEOUT = 3000")
      click_link "Flag"
      assert_selector "dialog .dialog-title", text: "Flag post ##{@post.id}"
    end

    should "not navigate when a link with data-method is clicked while its dialog is open" do
      fast_signin create(:approver_user)
      visit post_path(@post)
      click_link "Delete"
      assert_selector "dialog .dialog-title", text: "Delete post ##{@post.id}"

      count_requests
      click_link "Delete"

      assert_current_path post_path(@post)
      assert_selector "dialog", count: 1
      assert_equal 0, requests
    end

    should "open a second dialog when a different link is clicked" do
      open_flag_dialog
      find(".new-comment .expand-comment-response").click
      find(".new-comment .dtext-editor a[href='/static/dtext_help']").click

      assert_selector "dialog", count: 2
      assert_selector "dialog .dialog-title", text: "Flag post ##{@post.id}"
      assert_selector "dialog .dialog-title", text: "DText Help"
    end

    should "bring a dialog in front of other dialogs when clicked" do
      open_flag_dialog
      mouse_drag("dialog .dialog-title", dx: -100, dy: -80)

      find(".new-comment .expand-comment-response").click
      find(".new-comment .dtext-editor a[href='/static/dtext_help']").click
      assert_selector "dialog .dialog-title", text: "DText Help"

      flag_box = dialog_box("dialog:has(.dialog-title:text('Flag post'))")
      dtext_box = dialog_box("dialog:has(.dialog-title:text('DText Help'))")
      overlap_x = [flag_box["x"], dtext_box["x"]].max + 50
      overlap_y = [flag_box["y"], dtext_box["y"]].max + 50

      top_dialog_title = -> { page.evaluate_script("document.elementFromPoint(#{overlap_x}, #{overlap_y})?.closest('dialog')?.querySelector('.dialog-title')?.textContent") }

      assert_equal "DText Help", top_dialog_title.call

      page.driver.with_playwright_page do |playwright_page|
        playwright_page.mouse.click(flag_box["x"] + 20, flag_box["y"] + 15)
      end
      assert_equal "Flag post ##{@post.id}", top_dialog_title.call

      page.driver.with_playwright_page do |playwright_page|
        playwright_page.mouse.click(dtext_box["x"] + 20, dtext_box["y"] + 15)
      end
      assert_equal "DText Help", top_dialog_title.call
    end

    should "move when its title bar is dragged" do
      open_flag_dialog
      box = dialog_box
      mouse_drag("dialog .dialog-title", dx: -50, dy: 30)

      assert_in_delta box["x"] - 50, dialog_box["x"], 1
      assert_in_delta box["y"] + 30, dialog_box["y"], 1
    end

    should "stay on the screen when it's dragged past the edge" do
      open_flag_dialog
      mouse_drag("dialog .dialog-title", dx: -5000, dy: -5000)

      assert_equal [0, 0], dialog_box.values_at("x", "y").map(&:round)
    end

    should "resize when its bottom right corner is dragged, without moving its top left corner" do
      open_flag_dialog
      box = dialog_box
      mouse_drag("dialog .dialog-resize-handle", dx: -100, dy: 50)

      assert_in_delta box["x"], dialog_box["x"], 1
      assert_in_delta box["y"], dialog_box["y"], 1
      assert_in_delta box["width"] - 100, dialog_box["width"], 1
      assert_in_delta box["height"] + 50, dialog_box["height"], 1
    end

    should "not be resized narrower than its minimum width, and keep its buttons visible when it's made as short as possible" do
      open_flag_dialog
      mouse_drag("dialog .dialog-resize-handle", dx: -5000, dy: -5000)

      box = dialog_box
      assert_equal 300, box["width"].round

      all("dialog .dialog-buttons button").each do |button|
        button_box = button.with_playwright_element_handle(&:bounding_box)
        assert_operator button_box["x"], :>=, box["x"]
        assert_operator button_box["y"], :>=, box["y"]
        assert_operator button_box["x"] + button_box["width"], :<=, box["x"] + box["width"]
        assert_operator button_box["y"] + button_box["height"], :<=, box["y"] + box["height"]
      end
    end

    should "not shrink when it's resized while the window is shorter than the dialog's bottom edge" do
      open_flag_dialog
      mouse_drag("dialog .dialog-resize-handle", dx: 0, dy: 150)
      box = dialog_box

      # On iPhones, window.innerHeight shrinks when the page is zoomed in or the keyboard is open.
      page.execute_script("Object.defineProperty(window, 'innerHeight', { get: () => #{(box["y"] + 20).round} })")
      mouse_drag("dialog .dialog-resize-handle", dx: 0, dy: 10)

      assert_in_delta box["height"], dialog_box["height"], 1
    end

    should "ignore page shortcuts pressed inside it" do
      open_flag_dialog
      find("dialog .dialog-title").click
      send_global_key("f")

      assert_selector "dialog"
      assert_equal 0, @post.favorites.count
    end

    should "let the page behind it be used" do
      open_flag_dialog
      find("#tags").click

      assert_equal "tags", page.evaluate_script("document.activeElement.id")
      assert_selector "dialog"
    end

    should "show the Mac shortcuts in its hints on macOS" do
      emulate_mac
      visit post_path(@post)
      open_flag_dialog

      assert_selector "dialog .hint", text: "⌘Return to submit"
    end

    should "close the popup menu it was opened from" do
      comment = create(:comment, post: @post)
      visit post_path(@post)

      find("#comment_#{comment.id} .popup-menu-button").click
      assert_selector ".popup-menu-content", visible: :visible
      click_link "Report"

      assert_selector "dialog .dialog-title", text: "Report comment ##{comment.id}"
      assert_no_selector ".popup-menu-content", visible: :visible
    end
  end
end

class DialogMobileSystemTest < ApplicationSystemTestCase
  run_in :chromium, **MOBILE

  include DialogTestHelper

  # Drag a finger by (dx, dy) pixels with real touch events, starting from the center of the element matching the CSS selector.
  def touch_drag(selector, dx:, dy:)
    box = dialog_box(selector)
    x = box["x"] + (box["width"] / 2)
    y = box["y"] + (box["height"] / 2)

    page.driver.with_playwright_page do |playwright_page|
      cdp = playwright_page.context.new_cdp_session(playwright_page)
      cdp.send_message("Input.dispatchTouchEvent", params: { type: "touchStart", touchPoints: [{ x: x, y: y }] })
      (1..5).each do |step|
        sleep 0.02
        cdp.send_message("Input.dispatchTouchEvent", params: { type: "touchMove", touchPoints: [{ x: x + (dx * step / 5), y: y + (dy * step / 5) }] })
      end
      cdp.send_message("Input.dispatchTouchEvent", params: { type: "touchEnd", touchPoints: [] })
    end
  end

  context "A dialog on a touchscreen" do
    setup do
      @posts = create_list(:post, 3, tag_string: "touhou")
      @post = @posts[1]
      fast_signin create(:user, created_at: 1.month.ago)
      visit post_path(@post, q: "touhou")
      open_flag_dialog
    end

    should "move when its title bar is dragged" do
      box = dialog_box
      touch_drag("dialog .dialog-title", dx: -30, dy: 40)

      assert_in_delta box["x"] - 30, dialog_box["x"], 1
      assert_in_delta box["y"] + 40, dialog_box["y"], 1
    end

    should "resize when its bottom right corner is dragged" do
      box = dialog_box
      touch_drag("dialog .dialog-resize-handle", dx: -30, dy: 40)

      assert_in_delta box["width"] - 30, dialog_box["width"], 1
      assert_in_delta box["height"] + 40, dialog_box["height"], 1
    end

    should "stay on the screen when it's resized on a screen narrower than its minimum width" do
      page.driver.with_playwright_page { |playwright_page| playwright_page.viewport_size = { width: 280, height: 653 } }
      touch_drag("dialog .dialog-resize-handle", dx: -100, dy: 0)

      # Fixed elements are placed relative to the layout viewport, which is what getBoundingClientRect measures.
      left, right, window_width = page.evaluate_script("[$('dialog[open]')[0].getBoundingClientRect().left, $('dialog[open]')[0].getBoundingClientRect().right, window.innerWidth]")
      assert_operator left, :>=, 0
      assert_operator right, :<=, window_width
    end

    should "not go to another post when its title bar is dragged sideways" do
      touch_drag("dialog .dialog-title", dx: -200, dy: 0)
      sleep 0.5

      assert_current_path(post_path(@post, q: "touhou"))
    end
  end
end
