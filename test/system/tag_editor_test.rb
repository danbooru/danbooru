require "application_system_test_case"

class TagEditorSystemTest < ApplicationSystemTestCase
  run_in :chromium, :firefox, :webkit

  # Click the tag box with the caret at the `|` in `text`, and check the related tags show `tag` as the current tag.
  def assert_current_tag(tag, text)
    page.execute_script(<<~JS, text.delete("|"), text.index("|"))
      let [value, caret] = arguments;
      let textarea = document.querySelector("#post_tag_string");
      textarea.value = value;
      textarea.setSelectionRange(caret, caret);
      textarea.dispatchEvent(new MouseEvent("click", { bubbles: true }));
    JS

    assert_selector ".related-tags-current-tag", exact_text: tag
  end

  def assert_tag_box_focused_at_end
    focused, caret, length = page.evaluate_script(<<~JS)
      (textarea => [document.activeElement === textarea, textarea.selectionStart, textarea.value.length])(document.querySelector("#post_tag_string"))
    JS

    assert focused
    assert_equal length, caret
  end

  context "The tag editor" do
    setup do
      create(:tag, name: "solo", post_count: 1)
      @user = create(:gold_user, favorite_tags: "solo", blacklisted_tags: "", created_at: 1.month.ago)
      fast_signin @user
    end

    context "on the post page" do
      setup do
        @post = create(:post, tag_string: "1girl touhou", source: "")
        visit post_path(@post)
        find("#post-edit-link").click
      end

      should "show the post's tags in the tag box" do
        assert_equal %w[1girl touhou], find_field("post_tag_string").value.split.sort
      end

      should "focus the tag box with the caret at the end when the edit tab is opened" do
        assert_tag_box_focused_at_end
      end

      should "focus the tag box with the caret at the end when the edit dialog is opened" do
        find("#post_source").click
        find("#open-edit-dialog").click

        assert_selector "#edit-dialog #post_tag_string"
        assert_tag_box_focused_at_end
      end

      should "close autocomplete when the edit dialog is dragged" do
        find("#open-edit-dialog").click
        autocomplete("#post_tag_string", "so")
        assert_selector "ul.ui-autocomplete li[data-autocomplete-value='solo']"

        find("#edit-dialog .dialog-titlebar").drag_to(find("#image"))
        assert_no_selector "ul.ui-autocomplete li[data-autocomplete-value='solo']"
      end

      should "count the tags as they're typed" do
        assert_selector ".tag-count", exact_text: "2 / 20 tags"

        fill_in "post_tag_string", with: "1girl touhou 1GIRL solo "
        assert_selector ".tag-count", exact_text: "3 / 20 tags"
      end

      should "count the tags picked from autocomplete" do
        autocomplete("#post_tag_string", "1girl 1gir")
        assert_selector ".tag-count", exact_text: "2 / 20 tags"

        find("ul.ui-autocomplete li[data-autocomplete-value='1girl']").click
        assert_selector ".tag-count", exact_text: "1 / 20 tags"
      end

      should "count the tags in the edit dialog" do
        find("#open-edit-dialog").click
        fill_in "post_tag_string", with: "1girl touhou solo "

        assert_selector "#edit-dialog .tag-count", exact_text: "3 / 20 tags"
      end

      should "add a related tag to the tag box when clicked" do
        find("#related-tags-container .frequent-related-tags-column a[data-tag-name='solo']").click

        assert_includes find_field("post_tag_string").value.split, "solo"
        assert_selector ".tag-count", exact_text: "3 / 20 tags"
      end

      should "not add a related tag to the tag box when it's alt+clicked" do
        # Cancel the click after our click handler runs, since browsers do different things with alt+clicks.
        page.execute_script("window.addEventListener('click', e => e.preventDefault())")
        find("#related-tags-container .frequent-related-tags-column a[data-tag-name='solo']").click(:alt)

        assert_equal %w[1girl touhou], find_field("post_tag_string").value.split.sort
      end

      should "leave the caret at the end of the tag box when a related tag is clicked" do
        page.execute_script("document.querySelector('#post_tag_string').setSelectionRange(0, 0)")
        find("#related-tags-container .frequent-related-tags-column a[data-tag-name='solo']").click

        caret, length = page.evaluate_script("(t => [t.selectionStart, t.value.length])(document.querySelector('#post_tag_string'))")
        assert_equal length, caret
      end

      should "add a related tag to the tag box when its checkbox is checked" do
        page.execute_script("document.querySelector('#post_tag_string').setSelectionRange(0, 0)")
        row = find("#related-tags-container .frequent-related-tags-column li:has(a[data-tag-name='solo'])")
        row.hover
        row.find("input[type=checkbox]").click

        assert_match(/ solo \z/, find_field("post_tag_string").value)
        assert_selector ".tag-count", exact_text: "3 / 20 tags"
        caret, length = page.evaluate_script("(t => [t.selectionStart, t.value.length])(document.querySelector('#post_tag_string'))")
        assert_equal length, caret
      end

      should "remove a related tag from the tag box when clicked again" do
        fill_in "post_tag_string", with: "solos SOLO solo_hair\nsolo  touhou solo"
        find("#related-tags-container .frequent-related-tags-column a[data-tag-name='solo']").click

        assert_equal "solos solo_hair\n touhou ", find_field("post_tag_string").value
        assert_selector ".tag-count", exact_text: "3 / 20 tags"
      end

      should "show the tag at the caret as the current tag when the tag box is clicked" do
        assert_current_tag "abc", "|abc def"
        assert_current_tag "abc", "ab|c def"
        assert_current_tag "abc", "abc| def"
        assert_current_tag "def", "abc |def"
        assert_current_tag "def", "abc de|f"
        assert_current_tag "def", "abc def|"
        assert_current_tag "def", "abc def |"
        assert_current_tag "abc", "| abc def"
        assert_current_tag "abc", "abc  |  def"
      end

      should "open the related tags header link in a new tab when ctrl+clicked" do
        fill_in "post_tag_string", with: "1girl"
        assert_selector ".related-tags-current-tag[href='/posts?tags=1girl']"

        window = window_opened_by { find(".related-tags-current-tag").click(:control) }
        within_window(window) { assert_current_path posts_path(tags: "1girl") }
      end

      should "collapse and expand the related tags when the header is clicked" do
        create_list(:post, 2, tag_string: "1girl solo", source: "")
        fill_in "post_tag_string", with: "1girl"
        find(".related-tags-current-tag").click
        assert_visible ".general-related-tags-column .related-tags-body"

        find(".general-related-tags-column .related-tags-header").click
        assert_hidden ".general-related-tags-column .related-tags-body"

        find(".general-related-tags-column .related-tags-header").click
        assert_visible ".general-related-tags-column .related-tags-body"
      end

      should "not reload the related tags when they're expanded again for the same tag" do
        create_list(:post, 2, tag_string: "1girl solo", source: "")
        fill_in "post_tag_string", with: "1girl"
        find(".related-tags-current-tag").click
        within(".general-related-tags-column") { click_link "General" }

        find(".general-related-tags-column .related-tags-header").click
        find(".general-related-tags-column .related-tags-header").click

        assert_selector ".general-related-tags-column .spinner-icon.invisible", visible: :all
        assert_selector ".general-related-tags-column a.tab.active-tab", exact_text: "General"
      end

      should "reload the related tags when they're expanded again for a different tag" do
        create_list(:post, 2, tag_string: "1girl solo", source: "")
        create_list(:post, 2, tag_string: "touhou chen", source: "")
        fill_in "post_tag_string", with: "1girl"
        find(".related-tags-current-tag").click
        assert_selector ".general-related-tags-column a[data-tag-name='solo']"

        find(".general-related-tags-column .related-tags-header").click
        fill_in "post_tag_string", with: "touhou"
        find(".general-related-tags-column .related-tags-header").click

        assert_selector ".general-related-tags-column a[data-tag-name='chen']"
      end

      should "show an error notice and stop the spinner when loading the related tags fails" do
        page.driver.with_playwright_page do |playwright_page|
          playwright_page.route("**/related_tag.js?query=*", lambda do |route, _request|
            route.fulfill(status: 500, contentType: "text/html", body: "Server error")
          end)
        end

        fill_in "post_tag_string", with: "1girl"
        find(".related-tags-current-tag").click

        assert_notice "Error loading the related tags."
        assert_selector ".general-related-tags-column .spinner-icon.invisible", visible: :all
      end

      should "not follow the related tags header link when clicked" do
        fill_in "post_tag_string", with: "1girl"
        assert_selector ".related-tags-current-tag[href='/posts?tags=1girl']"

        assert_no_navigation { find(".related-tags-current-tag").click }
      end
    end

    should "show the user's recent tags when the edit tab is opened" do
      post = as(@user) { create(:post, tag_string: "touhou", source: "") }
      visit post_path(post)
      find("#post-edit-link").click

      assert_selector ".recent-related-tags-column a[data-tag-name='touhou']"
    end

    should "show an error when the recent and frequent tags fail to load" do
      visit post_path(create(:post, source: ""))
      page.driver.with_playwright_page do |playwright_page|
        playwright_page.route("**/related_tag.js*", ->(route, _request) { route.fulfill(status: 500, body: "") })
      end
      find("#post-edit-link").click

      assert_notice "Couldn't load your recent and frequent tags."
    end

    should "not show an error when loading the recent and frequent tags is aborted, like when leaving the page" do
      aborted = false
      visit post_path(create(:post, source: ""))
      page.driver.with_playwright_page do |playwright_page|
        playwright_page.route("**/related_tag.js*", lambda do |route, _request|
          route.abort
          aborted = true
        end)
      end
      find("#post-edit-link").click

      page.document.synchronize { aborted or raise Capybara::ExpectationNotMet, "The tags weren't requested" }
      # Wait until the failure has been handled and the notice would have opened.
      page.evaluate_async_script("const done = arguments[0]; const check = () => $.active ? setTimeout(check, 50) : setTimeout(done, 100); check()")
      assert_no_selector "#notice .prose", text: /\S/, visible: :all
    end

    context "in the post index quick edit form" do
      should "save the edited tags" do
        post = create(:post, tag_string: "1girl", source: "")
        visit posts_path
        select "Edit", from: "mode"
        within(post_selector(post)) { find(".post-preview-link").click }

        assert_tag_box_focused_at_end
        find_field("post_tag_string").send_keys("solo")
        click_button "Update"

        assert_no_selector "#quick-edit-div"
        assert_selector "#{post_selector(post)}[data-tags='1girl solo']"
        assert_equal "1girl solo", post.reload.tag_string
      end

      should "close the form and its autocomplete when cancelled" do
        post = create(:post, tag_string: "1girl", source: "")
        visit posts_path
        select "Edit", from: "mode"
        within(post_selector(post)) { find(".post-preview-link").click }

        find_field("post_tag_string").send_keys("so")
        assert_selector "ul.ui-autocomplete li[data-autocomplete-value='solo']"
        click_button "Cancel"

        assert_no_selector "#quick-edit-div"
        assert_no_selector "ul.ui-autocomplete li[data-autocomplete-value='solo']"
      end

      should "count the tags of the post being edited" do
        post1 = create(:post, tag_string: "1girl", source: "")
        post2 = create(:post, tag_string: "1girl touhou solo", source: "")
        visit posts_path
        select "Edit", from: "mode"

        within(post_selector(post1)) { find(".post-preview-link").click }
        assert_selector "#quick-edit-form .tag-count", exact_text: "1 / 20 tags"

        within(post_selector(post2)) { find(".post-preview-link").click }
        assert_selector "#quick-edit-form .tag-count", exact_text: "3 / 20 tags"
      end
    end
  end
end

class TagEditorWebkitSystemTest < ApplicationSystemTestCase
  run_in :webkit

  should "keep the tag box in view when opening the edit tab and loading the source data" do
    user = create(:user, created_at: 1.month.ago)
    post = create(:post, tag_string: (1..300).map { |i| "tag_#{i}" }.join(" "), source: "https://example.com/image.jpg")

    fast_signin user
    visit post_path(post)
    page.execute_script("document.querySelector('#side-edit-link').click()")

    assert_selector ".source-data:not(.loading) .source-data-content", wait: 15
    rect = page.evaluate_script("document.querySelector('#post_tag_string').getBoundingClientRect().toJSON()")
    assert_operator rect["top"], :>=, 0
    assert_operator rect["bottom"], :<=, page.evaluate_script("window.innerHeight")
  end
end
