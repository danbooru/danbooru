require "application_system_test_case"

class TagScriptSystemTest < ApplicationSystemTestCase
  run_in :chromium, :firefox, :webkit

  def tag_script_field
    find("#tag-script-field")
  end

  def switch_mode(mode)
    select mode, from: "mode"
  end

  # Insert a long script in one input event. Typing it one key at a time makes WebKit send an autocomplete request for
  # each key, and the post updates have to wait behind them.
  def insert_tag_script(text)
    tag_script_field.click
    page.driver.with_playwright_page { |playwright_page| playwright_page.keyboard.insert_text(text) }
  end

  # Click something that isn't a form field, to blur the tag script field without navigating away.
  def blur_tag_script_field
    find("#mode-box h2").click
  end

  def current_tag_script_slot
    page.evaluate_script("localStorage.getItem('current_tag_script_id')")
  end

  def saved_tag_script(slot)
    page.evaluate_script("localStorage.getItem('tag-script-#{slot}')")
  end

  def click_post(post)
    within(post_selector(post)) { find(".post-preview-link").click }
  end

  # Wait for the post's tag update to complete the AJAX request
  def assert_post_tags(post, tag_string)
    assert_selector "#{post_selector(post)}[data-tags='#{tag_string}']"
    assert_equal tag_string, post.reload.tag_string
  end

  # Mock Danbooru.Notice.info so we can check whether a notice was shown without
  # relying on matching its (possibly unchanged) text against whatever notice was already on screen.
  def spy_on_notices
    page.execute_script(<<~JS)
      window.__notices = [];
      Danbooru.Notice.info = (message) => window.__notices.push(message);
    JS
  end

  def notices_shown
    page.evaluate_script("window.__notices")
  end

  context "Tag script:" do
    setup do
      @user = create(:gold_user)
      @post = create(:post, tag_string: "1girl tagme")
      @other_post = create(:post, tag_string: "2girls")
    end

    context "for a non-gold user" do
      should "not show the mode menu" do
        fast_signin create(:user)
        visit posts_path

        assert_no_selector "#mode-box"
      end
    end

    context "for a user with an empty blacklist" do
      should "keep the post visible after applying the script" do
        fast_signin create(:gold_user, blacklisted_tags: "")
        visit posts_path

        switch_mode "Tag script"
        tag_script_field.set("solo")
        blur_tag_script_field
        click_post(@post)

        assert_post_tags(@post, "1girl solo tagme")
        assert_visible post_selector(@post)
      end
    end

    context "for a gold user" do
      setup do
        fast_signin @user
        visit posts_path
      end

      should "favorite and unfavorite posts without editing their tags" do
        version_count = @post.versions.count

        switch_mode "Favorite"
        click_post(@post)
        assert_notice "You have favorited this post"
        assert_equal(true, Favorite.exists?(post: @post, user: @user))

        switch_mode "Unfavorite"
        click_post(@post)
        assert_notice "You have unfavorited this post"
        assert_equal(false, Favorite.exists?(post: @post, user: @user))

        assert_equal(version_count, @post.versions.count)
        assert_equal("1girl tagme", @post.reload.tag_string)
      end

      should "show the tag script field and a notice when switching to tag script mode" do
        switch_mode "Tag script"

        assert_visible "#tag-script-field"
        assert_notice "Switched to tag script #1. To switch tag scripts, use the number keys."
        assert_equal "1", current_tag_script_slot
      end

      should "hide the tag script field when switching to a different mode" do
        switch_mode "Tag script"
        assert_visible "#tag-script-field"

        switch_mode "View"
        assert_hidden "#tag-script-field"
      end

      should "save the script to local storage when the field loses focus" do
        switch_mode "Tag script"

        tag_script_field.set("solo -tagme")
        blur_tag_script_field

        assert_equal "solo -tagme", saved_tag_script("1")
      end

      should "fall back to view mode when the saved mode is no longer an option" do
        page.execute_script("localStorage.setItem('mode', 'approve')")
        visit posts_path

        assert_equal "view", find("select[name=mode]").value
        assert_selector "body[data-mode-menu='view']:not([data-mode-menu-active='true'])"
        assert_equal "view", page.evaluate_script("localStorage.getItem('mode')")
      end

      should "switch back to view mode when the field is emptied and loses focus" do
        switch_mode "Tag script"
        tag_script_field.set("solo")
        blur_tag_script_field
        assert_equal "solo", saved_tag_script("1")

        tag_script_field.set("")
        blur_tag_script_field

        assert_equal "view", find("select[name=mode]").value
        assert_hidden "#tag-script-field"
      end

      should "apply the script to every post clicked while the mode is active" do
        switch_mode "Tag script"
        tag_script_field.set("solo")
        blur_tag_script_field

        click_post(@post)
        click_post(@other_post)

        assert_post_tags(@post, "1girl solo tagme")
        assert_post_tags(@other_post, "2girls solo")
      end

      should "only show the first few errors when many updates in the same batch fail" do
        page.driver.with_playwright_page do |playwright_page|
          playwright_page.route("**/posts/*.js", ->(route, _request) { route.abort })
        end
        page.execute_script("for (let id = 1; id <= 7; id++) Danbooru.Post.tag(id, 'solo')")

        assert_notice(/(Couldn't update post #\d\s+){5}and 2 more/)
      end

      should "show an error when the user was logged out in another tab" do
        switch_mode "Tag script"
        tag_script_field.set("solo")
        blur_tag_script_field
        page.driver.with_playwright_page do |playwright_page|
          playwright_page.route("**/posts/#{@post.id}.js", ->(route, _request) { route.fulfill(status: 403, body: "") })
        end
        click_post(@post)

        assert_notice "Couldn't update post ##{@post.id} (access denied)"
      end

      should "show an error and keep the form open when a quick edit fails" do
        page.driver.with_playwright_page do |playwright_page|
          playwright_page.route("**/posts/#{@post.id}.js", ->(route, _request) { route.fulfill(status: 429, body: "") })
        end

        switch_mode "Edit"
        click_post(@post)
        fill_in "post_tag_string", with: "1girl solo"
        click_button "Update"

        assert_notice "Couldn't update post ##{@post.id} (too many requests)"
        assert_visible "#quick-edit-form"
        assert_field "post_tag_string", with: "1girl solo"
      end

      should "keep showing the error when one update fails and a later one in the same batch succeeds" do
        switch_mode "Tag script"
        tag_script_field.set("solo")
        blur_tag_script_field

        page.driver.with_playwright_page do |playwright_page|
          pending_route = nil
          playwright_page.route("**/posts/#{@post.id}.js", ->(route, _request) { pending_route = route })
          playwright_page.route("**/posts/#{@other_post.id}.js", ->(route, _request) { route.fulfill(status: 429, body: "") })

          click_post(@post)
          click_post(@other_post)
          assert_notice "Couldn't update post ##{@other_post.id} (too many requests)"

          spy_on_notices
          pending_route.continue
        end

        assert_post_tags(@post, "1girl solo tagme")
        assert_equal [], notices_shown
        assert_notice "Couldn't update post ##{@other_post.id} (too many requests)"
        assert_equal "2girls", @other_post.reload.tag_string
      end

      should "show every error when several updates in the same batch fail" do
        switch_mode "Tag script"
        insert_tag_script("source:https://example.com/#{"x" * 1200}")
        blur_tag_script_field

        page.driver.with_playwright_page do |playwright_page|
          pending_route = nil
          playwright_page.route("**/posts/#{@post.id}.js", ->(route, _request) { pending_route = route })

          click_post(@post)
          click_post(@other_post)
          assert_notice(/Post ##{@other_post.id}: Source is too long/)
          pending_route.abort
        end

        assert_notice(/Post ##{@other_post.id}: Source is too long.*Couldn't update post ##{@post.id}/m)
      end

      should "keep showing the validation errors when the script makes a post invalid" do
        switch_mode "Tag script"
        insert_tag_script("source:https://example.com/#{"x" * 1200}")
        blur_tag_script_field

        spy_on_notices
        click_post(@post)

        assert_notice "Post ##{@post.id}: Source is too long (maximum is 1200 characters)"
        assert_equal ["Updating posts (1 pending)..."], notices_shown
      end

      should "switch between numbered script slots with the number keys and remember all scripts" do
        switch_mode "Tag script"
        tag_script_field.set("solo -tagme")
        blur_tag_script_field

        send_global_key("2")

        assert_notice "Switched to tag script #2. To switch tag scripts, use the number keys."
        assert_equal "2", current_tag_script_slot
        assert_equal "", tag_script_field.value

        tag_script_field.set("1boy")
        blur_tag_script_field
        assert_equal "1boy", saved_tag_script("2")

        send_global_key("1")
        assert_notice "Switched to tag script #1. To switch tag scripts, use the number keys."
        assert_equal "1", current_tag_script_slot
        assert_equal "solo -tagme", tag_script_field.value

        click_post(@other_post)
        assert_post_tags(@other_post, "2girls solo")
      end

      should "ignore symbols typed with shift on the number keys" do
        switch_mode "Tag script"
        tag_script_field.set("solo")
        blur_tag_script_field

        # On a UK keyboard, shift+3 types "£".
        send_keydown(key: "£", code: "Digit3", shiftKey: true)

        assert_equal "1", current_tag_script_slot
      end

      should "switch tag scripts with shift and a number key on layouts that type digits with shift" do
        switch_mode "Tag script"
        tag_script_field.set("solo")
        blur_tag_script_field

        # On a French AZERTY keyboard, the 2 key types "é", and shift+2 types "2".
        send_keydown(key: "2", code: "Digit2", shiftKey: true)

        assert_notice "Switched to tag script #2. To switch tag scripts, use the number keys."
        assert_equal "2", current_tag_script_slot
      end

      should "ignore the number key shortcuts while not in tag script mode" do
        send_global_key("2")

        assert_equal "view", find("select[name=mode]").value
        assert_hidden "#tag-script-field"
        assert_no_selector "#notice span.prose", text: /Switched to tag script/
      end
    end
  end
end
