require "application_system_test_case"

class KeyboardShortcutsTest < ChromeSystemTestCase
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

    should "work with caps lock on" do
      create_list(:post, 2)
      visit_with_shortcuts posts_path(limit: 1)

      send_keydown(key: "D", code: "KeyD")

      assert_selector "span.paginator-current", text: "2"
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
