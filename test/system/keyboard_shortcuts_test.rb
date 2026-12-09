require "application_system_test_case"

class KeyboardShortcutsSystemTest < ApplicationSystemTestCase
  run_in :chromium, :firefox

  # Wait for the shortcuts to be bound before pressing keys.
  def visit_with_shortcuts(path)
    visit path
    assert_selector "[data-shortcut][title^='Shortcut is']", visible: :all
  end

  context "Keyboard shortcuts" do
    should "open the keyboard shortcuts help with ?" do
      visit_with_shortcuts posts_path
      send_global_key("Shift+Slash")

      assert_selector ".ui-dialog", text: "Keyboard Shortcuts"
    end

    should "open the keyboard shortcuts help with ? on layouts where ? isn't shift+/" do
      visit_with_shortcuts posts_path

      # On a French AZERTY keyboard, ? is shift+, on the key in the same place as M on a US keyboard.
      send_keydown(key: "?", code: "KeyM", shiftKey: true)

      assert_selector ".ui-dialog", text: "Keyboard Shortcuts"
    end

    should "use the key's position for letter shortcuts on non-Latin layouts" do
      create_list(:post, 2)
      visit_with_shortcuts posts_path(limit: 1)

      # On a Russian keyboard, the D key types "в".
      send_keydown(key: "в", code: "KeyD")

      assert_selector "span.paginator-current", text: "2"
    end

    should "use the key's position on non-Latin layouts without letter case" do
      create_list(:post, 2)
      visit_with_shortcuts posts_path(limit: 1)

      # On a Hebrew keyboard, the D key types "ג".
      send_keydown(key: "ג", code: "KeyD")

      assert_selector "span.paginator-current", text: "2"
    end

    should "go to the next page with d or the right arrow key" do
      create_list(:post, 3)
      visit_with_shortcuts posts_path(limit: 1)

      send_global_key("d")
      assert_selector "span.paginator-current", text: "2"

      send_global_key("ArrowRight")
      assert_selector "span.paginator-current", text: "3"
    end

    should "focus the search box with q" do
      visit_with_shortcuts posts_path
      send_global_key("q")

      assert_equal "tags", page.evaluate_script("document.activeElement.name")
      assert_equal "", find_field("tags").value
    end

    should "scroll with s and w" do
      visit_with_shortcuts posts_path
      page.execute_script("document.body.style.height = '3000px'")

      send_global_key("s")
      scrolled_down = page.evaluate_script("window.scrollY")
      assert_operator scrolled_down, :>, 0

      send_global_key("w")
      assert_operator page.evaluate_script("window.scrollY"), :<, scrolled_down
    end

    should "ignore shortcuts typed in text fields" do
      create_list(:post, 2)
      visit_with_shortcuts posts_path(limit: 1)

      find_field("tags").send_keys("d")

      assert_equal "d", find_field("tags").value
      assert_selector "span.paginator-current", text: "1"
    end

    should "trigger shortcuts while a checkbox is focused" do
      create_list(:post, 2)
      visit_with_shortcuts posts_path(limit: 1)
      page.execute_script(<<~JS)
        const checkbox = document.createElement("input");
        checkbox.type = "checkbox";
        document.body.append(checkbox);
        checkbox.focus();
      JS

      send_global_key("d")

      assert_selector "span.paginator-current", text: "2"
    end

    should "show Cmd+Return in the hints for submitting forms on macOS" do
      emulate_mac
      fast_signin create(:user)
      visit_with_shortcuts post_path(create(:post))
      click_link "post-edit-link"

      assert_selector ".hint", text: "⌘Return to submit"
    end

    should "show Cmd+Return in the hints for submitting forms in dialogs on macOS" do
      emulate_mac
      fast_signin create(:user, created_at: 1.month.ago)
      visit_with_shortcuts post_path(create(:post))
      click_link "Flag"

      assert_selector ".ui-dialog .hint", text: "⌘Return to submit"
    end

    should "work with caps lock on" do
      create_list(:post, 2)
      visit_with_shortcuts posts_path(limit: 1)

      send_keydown(key: "D", code: "KeyD")

      assert_selector "span.paginator-current", text: "2"
    end

    should "ignore keys that were already handled by something else" do
      create_list(:post, 2)
      visit_with_shortcuts posts_path(limit: 1)
      page.execute_script(<<~JS)
        const widget = document.createElement("div");
        widget.tabIndex = 0;
        widget.addEventListener("keydown", event => event.preventDefault());
        document.body.append(widget);
        widget.focus();
      JS

      send_global_key("d")

      assert_selector "span.paginator-current", text: "1"
    end

    should "ignore page shortcuts pressed inside a modal dialog" do
      create_list(:post, 2)
      visit_with_shortcuts posts_path(limit: 1)
      send_global_key("Shift+Slash")
      assert_selector ".ui-dialog", text: "Keyboard Shortcuts"

      send_global_key("d")

      assert_selector ".ui-dialog", text: "Keyboard Shortcuts"
      assert_selector "span.paginator-current", text: "1"
    end

    should "trigger page shortcuts pressed inside a non-modal dialog" do
      fast_signin create(:user)
      visit_with_shortcuts post_path(create(:post))
      send_global_key("Shift+KeyE")
      find(".ui-dialog:has(#edit-dialog) .ui-dialog-titlebar-close").evaluate_script("this.focus()")

      send_global_key("Shift+Slash")

      assert_selector ".ui-dialog", text: "Keyboard Shortcuts"
    end

    should "open the keyboard shortcuts help only once when ? is pressed twice" do
      visit_with_shortcuts posts_path
      send_global_key("Shift+Slash")
      send_global_key("Shift+Slash")
      assert_selector ".ui-dialog"
      page.evaluate_async_script("const done = arguments[0]; const check = () => $.active ? setTimeout(check, 50) : done(); check();")

      assert_selector ".ui-dialog", count: 1
    end

    should "reopen the keyboard shortcuts help after closing it" do
      visit_with_shortcuts posts_path
      send_global_key("Shift+Slash")
      assert_selector ".ui-dialog", text: "Keyboard Shortcuts"
      send_global_key("Escape")
      assert_no_selector ".ui-dialog", text: "Keyboard Shortcuts"

      send_global_key("Shift+Slash")

      assert_selector ".ui-dialog", text: "Keyboard Shortcuts", count: 1
    end

    context "on a post page" do
      setup do
        @user = create(:user)
        @post = create(:post)
        fast_signin(@user)
        visit_with_shortcuts post_path(@post)
        record_clicks
      end

      should "go to a page with g and a key, without triggering the post's shortcut for the key" do
        send_global_key("g")
        send_global_key("f")

        assert_equal ["nav-forum"], clicked_links
      end

      should "go to a page with g and a key on non-Latin keyboard layouts" do
        # On a Russian keyboard, the G and F keys type "п" and "а".
        send_keydown(key: "п", code: "KeyG")
        send_keydown(key: "а", code: "KeyF")

        assert_equal ["nav-forum"], clicked_links
      end

      should "add the post to a favorite group with shift+g" do
        send_global_key("Shift+KeyG")

        assert_equal ["open-favgroup-dialog-link"], clicked_links
      end

      should "trigger a shortcut once when several elements have it" do
        # The Edit link and the tag field both have the "e" shortcut.
        send_global_key("e")

        assert_equal ["post-edit-link"], clicked_links
      end
    end

    should "close notices with esc" do
      visit_with_shortcuts posts_path
      page.execute_script("Danbooru.notice('hello')")
      assert_notice "hello"

      send_global_key("Escape")
      assert_no_selector "#notice span.prose", visible: true
    end

    should "trigger shortcuts with shift" do
      user = create(:user)
      favgroup = create(:favorite_group, creator: user)
      fast_signin(user)
      visit_with_shortcuts favorite_group_path(favgroup)

      accept_confirm("Are you sure you want to delete this favorite group?") { send_global_key("Shift+KeyD") }

      assert_notice "Favorite group deleted"
      assert_nil FavoriteGroup.find_by(id: favgroup.id)
    end
  end
end

class KeyboardShortcutsChromiumSystemTest < ApplicationSystemTestCase
  run_in :chromium

  context "Keyboard shortcuts" do
    should "not submit forms with ctrl+enter while an IME is composing text" do
      visit posts_path
      assert_selector "[data-shortcut][title^='Shortcut is']", visible: :all
      page.execute_script(<<~JS)
        window.submitted = false;
        document.addEventListener("submit", event => { window.submitted = true; event.preventDefault(); }, true);
      JS
      find_field("tags").click

      # Type Japanese with an IME through Chrome's DevTools protocol, which sends the same events as a real IME.
      page.driver.with_playwright_page do |playwright_page|
        cdp = playwright_page.context.new_cdp_session(playwright_page)
        ctrl_enter = { type: "rawKeyDown", key: "Enter", code: "Enter", windowsVirtualKeyCode: 13, modifiers: 2 }

        cdp.send_message("Input.imeSetComposition", params: { text: "にほん", selectionStart: 3, selectionEnd: 3 })
        cdp.send_message("Input.dispatchKeyEvent", params: ctrl_enter)
        assert_equal false, page.evaluate_script("window.submitted")

        cdp.send_message("Input.insertText", params: { text: "日本" })
        cdp.send_message("Input.dispatchKeyEvent", params: ctrl_enter)
      end

      assert_equal "日本", find_field("tags").value
      assert_equal true, page.evaluate_script("window.submitted")
    end
  end
end

class KeyboardShortcutsWebkitSystemTest < ApplicationSystemTestCase
  run_in :webkit

  context "Keyboard shortcuts" do
    should "not submit forms with ctrl+enter while an IME is composing text" do
      visit posts_path
      assert_selector "[data-shortcut][title^='Shortcut is']", visible: :all
      page.execute_script(<<~JS)
        window.submitted = false;
        document.addEventListener("submit", event => { window.submitted = true; event.preventDefault(); }, true);
      JS

      # Safari sends keyCode 229 for the Enter that confirms IME text, without setting isComposing. Playwright can't
      # type with an IME in WebKit, so fake the event.
      send_keydown(find_field("tags"), key: "Enter", code: "Enter", ctrlKey: true, key_code: 229)

      assert_equal false, page.evaluate_script("window.submitted")
    end
  end
end
