require "application_system_test_case"

class PostSystemTest < ApplicationSystemTestCase
  run_in :chromium, :firefox, :webkit

  setup do
    @user = create(:user, created_at: 1.month.ago)
    @post = create(:post, tag_string: "1girl solo", source: "https://example.com/image.jpg")
  end

  def assert_current_post_scrolled_into_view
    page.document.synchronize do
      page.evaluate_script("document.querySelector('.post-relationship-previews .posts-container').scrollLeft > 0") or raise Capybara::ExpectationNotMet, "The current post wasn't scrolled into view"
    end
  end

  context "Post:" do
    should "change the thumbnail size from the Size menu on the post index" do
      visit posts_path

      find(".preview-size-menu .popup-menu-button").click
      find(".preview-size-menu .popup-menu-content a", text: "Large").click

      assert_selector ".post-preview.post-preview-225"
      assert_no_current_path(/size=/)
      assert_equal "225", page.driver.with_playwright_page { |playwright_page| playwright_page.context.cookies.find { |cookie| cookie["name"] == "post_preview_size" }&.dig("value") }
    end

    should "open the size in a new tab without changing the thumbnail size when a Size menu item is ctrl+clicked" do
      visit posts_path

      find(".preview-size-menu .popup-menu-button").click
      window = window_opened_by { find(".preview-size-menu .popup-menu-content a", text: "Large").click(:control) }

      within_window(window) { assert_current_path(/size=225/) }
      assert_selector ".post-preview.post-preview-180"
      assert_nil page.driver.with_playwright_page { |playwright_page| playwright_page.context.cookies.find { |cookie| cookie["name"] == "post_preview_size" } }
    end

    should "open a new tab without changing the setting when Show scores or Hide scores is ctrl+clicked" do
      visit posts_path
      find(".post-preview-options-menu .popup-menu-button").click
      window = window_opened_by { find("a.post-preview-show-votes").click(:control) }
      within_window(window) { assert_current_path(/show_votes=true/) }

      visit posts_path
      assert_no_selector ".post-preview-show-votes .post-preview-score"
      find(".post-preview-options-menu .popup-menu-button").click
      find("a.post-preview-show-votes").click
      assert_selector ".post-preview-show-votes .post-preview-score"

      find(".post-preview-options-menu .popup-menu-button").click
      window = window_opened_by { find("a.post-preview-hide-votes").click(:control) }
      visit posts_path
      assert_selector ".post-preview-show-votes .post-preview-score"

      within_window(window) do
        assert_current_path(/show_votes=false/)
        assert_selector ".post-preview"
        assert_no_selector ".post-preview-show-votes .post-preview-score"
      end
    end

    should "change the setting when Show scores or Hide scores is clicked on a page with the show_votes URL param" do
      visit posts_path(show_votes: true)
      find(".post-preview-options-menu .popup-menu-button").click
      find("a.post-preview-hide-votes").click
      assert_no_selector ".post-preview-show-votes .post-preview-score"
      assert_no_current_path(/show_votes=/)

      visit posts_path(show_votes: false)
      find(".post-preview-options-menu .popup-menu-button").click
      find("a.post-preview-show-votes").click
      assert_selector ".post-preview-show-votes .post-preview-score"
      assert_no_current_path(/show_votes=/)
    end

    should "stay on the same search and page when Show scores is clicked" do
      create(:post, tag_string: "1girl")
      visit posts_path(tags: "1girl", limit: 1, page: 2)

      find(".post-preview-options-menu .popup-menu-button").click
      find("a.post-preview-show-votes").click

      assert_selector ".post-preview-show-votes .post-preview-score"
      assert_current_path posts_path(tags: "1girl", limit: 1, page: 2)
    end

    should "open the artist page in a new tab without showing the excerpt when the Artist tab is ctrl+clicked" do
      artist = create(:artist, name: "bkub")
      create(:post, tag_string: "artist:bkub")
      visit posts_path(tags: "bkub")

      window = window_opened_by { find("#show-excerpt-link").click(:control) }
      within_window(window) { assert_current_path artist_path(artist) }
      assert_hidden "#excerpt"
    end

    should "switch between the posts and the excerpt" do
      create(:wiki_page, title: "solo", body: "One character.")
      visit posts_path(tags: "solo")
      assert_visible "#posts"
      assert_hidden "#excerpt"

      assert_no_navigation { find("#show-excerpt-link").click }
      assert_visible "#excerpt", text: "One character."
      assert_hidden "#posts"

      assert_no_navigation { find("#show-posts-link").click }
      assert_visible "#posts"
      assert_hidden "#excerpt"
    end

    should "only edit the wiki page with e while the excerpt is open" do
      wiki_page = create(:wiki_page, title: "solo")
      fast_signin @user
      visit posts_path(tags: "solo")

      assert_no_navigation { send_global_key("e") }

      find("#show-excerpt-link").click
      assert_visible "#excerpt"
      send_global_key("e")
      assert_current_path edit_wiki_page_path(wiki_page.id)
    end

    should "stop loading and show an error when fetching the source data fails" do
      Source::Extractor::Null.any_instance.stubs(:to_h).raises(TypeError, "no implicit conversion of nil into String")

      fast_signin @user
      visit post_path(@post)
      find("#post-edit-link").click

      assert_selector "#notice", text: "Error fetching source data (error: 500 Internal Server Error)"
      assert_selector ".source-data:not(.loading) .source-data-fetch"
    end

    should "show the editing interface" do
      fast_signin @user
      visit post_path(@post)
      find("#post-edit-link").click

      assert_visible "#edit"
      assert_field "post_source", with: "https://example.com/image.jpg"
    end

    should "hide and show the parent and child post previews, and remember the setting" do
      create(:post, parent: @post)
      visit post_path(@post)
      assert_visible ".post-relationship-previews"

      assert_no_navigation { click_link "« hide" }
      assert_hidden ".post-relationship-previews"

      visit post_path(@post)
      assert_hidden ".post-relationship-previews"

      click_link "show »"
      assert_visible ".post-relationship-previews"

      visit post_path(@post)
      assert_visible ".post-relationship-previews"
    end

    should "keep the parent and child post previews hidden after pressing the back button" do
      child = create(:post, parent: @post)
      visit post_path(@post)
      assert_visible ".post-relationship-previews"

      visit post_path(child)
      click_link "« hide"
      assert_hidden ".post-relationship-previews"

      page.go_back
      assert_current_path post_path(@post)
      assert_hidden ".post-relationship-previews"
    end

    should "scroll the parent and child post previews to the current post" do
      parent = create(:post_with_file, filename: "jpg/test.jpg")
      create(:post_with_file, filename: "png/test.png", parent: parent)
      create(:post_with_file, filename: "gif/test.gif", parent: parent)
      post = create(:post_with_file, filename: "webp/test.webp", parent: parent)

      page.current_window.resize_to(390, 700)
      visit post_path(post)
      assert_current_post_scrolled_into_view

      click_link "« hide"
      click_link "show »"
      assert_visible ".post-relationship-previews"
      assert_current_post_scrolled_into_view
    end

    should "toggle the image size with v" do
      @post.update!(image_width: 5000, image_height: 5000)
      visit post_path(@post)
      assert_selector "#image-resize-notice"
      page.execute_script("document.activeElement.blur()")
      initial_size = find("body")["data-post-current-image-size"]
      toggled_size = (initial_size == "large") ? "original" : "large"

      send_global_key("v")
      assert_selector "body[data-post-current-image-size='#{toggled_size}']"

      send_global_key("v")
      assert_selector "body[data-post-current-image-size='#{initial_size}']"
    end

    should "open the image in a new tab when View original or View smaller is ctrl+clicked" do
      @post.update!(image_width: 5000, image_height: 5000)
      visit post_path(@post)

      window = window_opened_by { find("#post-option-view-original a").click(:control) }
      within_window(window) { assert_current_path(%r{/original/}) }
      assert_selector "body[data-post-current-image-size='large']"

      find("#post-option-view-original a").click
      assert_selector "body[data-post-current-image-size='original']"

      window = window_opened_by { find("#post-option-view-large a").click(:control) }
      within_window(window) { assert_current_path(%r{/sample/}) }
      assert_selector "body[data-post-current-image-size='original']"
    end

    should "open the original image when view original is clicked in a narrow window" do
      @post.update!(image_width: 5000, image_height: 5000)
      page.current_window.resize_to(620, 800)
      visit post_path(@post)

      find("#image-resize-notice a").click
      assert_current_path(%r{/original/})
    end

    should "open, close, and submit the tag edit dialog" do
      fast_signin @user
      visit post_path(@post)
      find("#post-edit-link").click
      find("#open-edit-dialog").click

      assert_selector "dialog#edit-dialog .dialog-title", text: "Edit tags"
      assert_selector "dialog#edit-dialog #form"
      assert_equal "post_tag_string", page.evaluate_script("document.activeElement.id")
      assert_no_selector "dialog#edit-dialog #post_source", visible: :visible
      assert_no_selector "dialog#edit-dialog #post_parent_id", visible: :visible

      # Closing moves the form back to the edit section without losing edits.
      fill_in "post_tag_string", with: "1girl solo blue_eyes"
      page.execute_script("$('#post_tag_string').autocomplete('close')")
      send_global_key("Escape")
      assert_no_selector "dialog#edit-dialog"
      assert_selector "#edit #form"
      assert_visible "#post_source"
      assert_field "post_tag_string", with: "1girl solo blue_eyes"

      # Reopening and submitting updates the post.
      find("#open-edit-dialog").click
      assert_selector "dialog#edit-dialog #form"
      within("dialog#edit-dialog") { click_button "Update" }

      assert_no_selector "dialog#edit-dialog"
      assert_text "blue_eyes"
      assert_equal "1girl blue_eyes solo", @post.reload.tag_string
    end

    should "switch to the edit tab when the tag edit dialog is opened from the comments tab" do
      fast_signin @user
      visit post_path(@post)
      assert_visible "#comments"
      send_global_key("Shift+E")

      assert_selector "dialog#edit-dialog #form"
      assert_hidden "#comments"
      assert_selector "#post-sections li.active #post-edit-link"

      find("dialog#edit-dialog .dialog-close-button").click
      assert_visible "#edit #form"
    end

    should "keep the tag edit dialog opaque until the mouse leaves it" do
      fast_signin @user
      visit post_path(@post)
      page.driver.with_playwright_page { |playwright_page| playwright_page.mouse.move(2, 2) }
      send_global_key("Shift+E")

      dialog = find("dialog#edit-dialog")
      assert_equal "post_tag_string", page.evaluate_script("document.activeElement.id")
      dialog.assert_matches_style(opacity: "1")

      dialog.hover
      page.driver.with_playwright_page { |playwright_page| playwright_page.mouse.move(2, 2) }
      dialog.assert_matches_style(opacity: "0.6")

      dialog.hover
      dialog.assert_matches_style(opacity: "1")
    end

    should "show autocomplete results above the tag edit dialog even with another dialog open" do
      create(:tag, name: "touhou", post_count: 1)
      fast_signin @user
      visit post_path(@post)

      click_link "Flag"
      assert_selector "dialog .dialog-title", text: "Flag post ##{@post.id}"

      find("#post-edit-link").click
      find("#open-edit-dialog").click
      assert_selector "dialog#edit-dialog"

      assert_clicked_autocomplete_equals("touhou ", "tou", selector: "#post_tag_string")
    end

    should "show the appeal modal" do
      fast_signin @user

      @post = create(:deleted_post)
      visit post_path(@post)
      click_link "Appeal"
      assert_selector "dialog .dialog-title", text: "Appeal post ##{@post.id}"
      within("dialog") do
        assert_button "Appeal"
        assert_button "Cancel"
      end
    end

    should "show the delete modal" do
      fast_signin create(:approver_user)
      visit post_path(@post)
      click_link "Delete"

      assert_selector "dialog .dialog-title", text: "Delete post ##{@post.id}"
      within("dialog") do
        assert_button "Delete"
        assert_button "Cancel"
      end
    end

    should "add the post to a pool from the add to pool dialog" do
      pool = as(@user) { create(:pool) }
      fast_signin @user
      visit post_path(@post)

      click_link "Add to pool"
      within("dialog") do
        fill_in "Pool Name", with: pool.name
        click_button "Add"
      end

      assert_no_selector "dialog"
      assert_text pool.pretty_name
      assert_equal [@post.id], pool.reload.post_ids
    end

    should "save a search from the save search dialog" do
      create(:tag, name: "touhou", post_count: 1)
      fast_signin @user
      visit posts_path(tags: "touhou")

      click_button "Save search"
      within("dialog") do
        assert_field "saved_search_query", with: "touhou"
        fill_in "Labels", with: "fav"
        click_button "Create"
      end

      assert_notice "Search 'touhou' was saved"
      assert_no_selector "dialog"
      assert_equal ["fav"], @user.saved_searches.last.labels
    end

    should "show autocomplete results inside the save search dialog" do
      create(:tag, name: "touhou", post_count: 1)
      fast_signin @user
      visit posts_path

      click_button "Save search"
      assert_clicked_autocomplete_equals("touhou ", "tou", selector: "#saved_search_query")
    end

    should "edit a saved search in a dialog from the saved searches index" do
      saved_search = create(:saved_search, user: @user, query: "touhou", labels: ["old"])
      fast_signin @user
      visit saved_searches_path

      within("#saved-search-#{saved_search.id}") { click_link "edit" }
      within("dialog") do
        assert_selector ".dialog-title", text: "Edit saved search"
        assert_field "saved_search_query", with: "touhou"
        fill_in "Labels", with: "new"
        click_button "Update"
      end

      assert_no_selector "dialog"
      assert_text "new"
      assert_equal ["new"], saved_search.reload.labels
    end

    should "show the artist commentary modal with the commentary buttons" do
      fast_signin @user
      visit post_path(@post)

      click_link "Add commentary"
      assert_selector "dialog .dialog-title", text: "Add artist commentary for post ##{@post.id}"

      within("dialog") do
        assert_button "Fetch"
        assert_button "Create"
        assert_button "Cancel"
      end
    end

    should "fill the artist commentary modal with the existing commentary" do
      create(:artist_commentary, post: @post, original_title: "orig title", original_description: "orig desc", translated_title: "trans title", translated_description: "trans desc")
      fast_signin @user
      visit post_path(@post)

      click_link "Add commentary"
      within("dialog") do
        assert_field "artist_commentary_original_title", with: "orig title"
        assert_field "artist_commentary_original_description", with: "orig desc"
        assert_field "artist_commentary_translated_title", with: "trans title"
        assert_field "artist_commentary_translated_description", with: "trans desc"
      end
    end

    context "a post from a custom domain" do
      setup do
        @post = create(:post, source: "https://panchokworkshop.com/520")
        fast_signin @user
        visit post_path(@post)
      end

      should "fetch the source data when editing the post, and prefill the new artist page" do
        find("#post-edit-link").click
        assert_selector ".source-data", text: "거친펜촉", wait: 30

        within_window(window_opened_by { click_link "Create new artist" }) do
          assert_field "Other names", with: "거친펜촉"
          assert_field "URLs", with: "https://panchokworkshop.com"
        end
      end

      should "fetch the commentary" do
        click_link "Add commentary"

        within("dialog") do
          click_button "Fetch"
          assert_field "artist_commentary_original_title", with: "202110 Mask", wait: 30
        end
      end
    end

    context "fetching commentary from another post" do
      setup do
        create(:artist_commentary, post: @post, original_title: "orig title", original_description: "orig desc")
        @other_post = create(:post, source: "https://example.com/other.jpg")
      end

      should "append the fetched commentary to the existing commentary" do
        create(:artist_commentary, post: @other_post, original_title: "other title", original_description: "other desc")
        fast_signin @user
        visit post_path(@post)

        click_link "Add commentary"
        within("dialog") do
          select "Post", from: "commentary_source_type"
          fill_in "commentary_post_id", with: @other_post.id
          click_button "Fetch"

          assert_field "artist_commentary_original_description", with: "orig desc\n\n[tn]\nSource: https://example.com/image.jpg\n[/tn]\n\nh6. other title\n\nother desc\n\n[tn]\nSource: post ##{@other_post.id}\n[/tn]"
          assert_field "artist_commentary_original_title", with: "orig title"
        end
      end

      should "not remove the existing description if the fetched commentary has no description" do
        create(:artist_commentary, post: @other_post, original_title: "other title", original_description: "")
        fast_signin @user
        visit post_path(@post)

        click_link "Add commentary"
        within("dialog") do
          select "Post", from: "commentary_source_type"
          fill_in "commentary_post_id", with: @other_post.id
          click_button "Fetch"

          assert_selector ".field_with_errors #artist_commentary_original_title"
          assert_field "artist_commentary_original_description", with: "orig desc"
        end
      end

      should "not append the fetched description if it only differs in line endings" do
        as(@user) { @post.artist_commentary.update!(original_description: "line one\r\nline two") }
        create(:artist_commentary, post: @other_post, original_title: "orig title", original_description: "line one\r\nline two")
        fast_signin @user
        visit post_path(@post)

        click_link "Add commentary"
        within("dialog") do
          select "Post", from: "commentary_source_type"
          fill_in "commentary_post_id", with: @other_post.id
          click_button "Fetch"
        end

        assert_notice
        assert_field "artist_commentary_original_description", with: "line one\nline two"
      end

      should "not report a conflict when the fetched commentary has no translation" do
        as(@user) { @post.artist_commentary.update!(translated_title: "trans title", translated_description: "trans desc") }
        create(:artist_commentary, post: @other_post, original_title: "orig title", original_description: "orig desc", translated_title: "", translated_description: "")
        fast_signin @user
        visit post_path(@post)

        click_link "Add commentary"
        within("dialog") do
          select "Post", from: "commentary_source_type"
          fill_in "commentary_post_id", with: @other_post.id
          click_button "Fetch"
        end

        assert_notice "Artist commentary copied."
        assert_no_selector "dialog .field_with_errors"
        assert_field "artist_commentary_translated_title", with: "trans title"
        assert_field "artist_commentary_translated_description", with: "trans desc"
      end
    end

    should "not copy notes when the copy notes prompt is cancelled" do
      as(@user) { create(:note, post: @post) }
      @other_post = create(:post)
      fast_signin @user
      visit post_path(@post)
      page.execute_script("window.__errors = []; Danbooru.Notice.error = (message) => window.__errors.push(message);")

      dismiss_prompt { click_link "Copy notes" }
      accept_prompt(with: "not a number") { click_link "Copy notes" }
      accept_prompt(with: @other_post.id.to_s) { click_link "Copy notes" }

      assert_notice "Successfully copied notes to post ##{@other_post.id}"
      assert_equal [], page.evaluate_script("window.__errors")
      assert_equal 1, @other_post.notes.count
    end

    should "show an error when notes can't be copied" do
      as(@user) { create(:note, post: @post) }
      fast_signin @user
      visit post_path(@post)

      accept_prompt(with: "0") { click_link "Copy notes" }
      assert_notice "Error: Invalid destination post"

      accept_prompt(with: @post.id.to_s) { click_link "Copy notes" }
      assert_notice "Error: Source and destination posts are the same"
    end

    should "edit the labels of an existing search from the save search dialog" do
      @saved_search = create(:saved_search, user: @user, query: "solo", label_string: "artist")
      fast_signin @user
      visit posts_path(tags: "solo")

      fill_in "tags", with: "1girl"
      click_button "Edit saved search"
      assert_field "Query", with: "solo"
      assert_field "Labels", with: "artist"
      fill_in "Labels", with: "artist favorite"
      click_button "Update"

      assert_selector "#notice", text: "Search updated"
      assert_equal [["solo", %w[artist favorite]]], @user.saved_searches.pluck(:query, :labels)
    end

    should "add the post to a favgroup from the favgroup dialog" do
      @favgroup = create(:favorite_group, creator: @user)
      fast_signin @user
      visit post_path(@post)

      click_link "Add to fav group"
      assert_link @favgroup.pretty_name, href: favorite_group_path(@favgroup)

      click_link @favgroup.pretty_name
      assert_selector "#notice", text: "Added post to favorite group #{@favgroup.pretty_name}"
      assert_equal [@post.id], @favgroup.reload.post_ids
    end

    should "show an error when adding the post to a favgroup fails" do
      @favgroup = create(:favorite_group, creator: @user)
      fast_signin @user
      visit post_path(@post)
      stub_browser_request("**/favorite_groups/*/add_post.js", status: 429, body: "")

      click_link "Add to fav group"
      click_link @favgroup.pretty_name
      assert_notice "Couldn't add the post to the favorite group. Try again."
    end

    should "let the browser handle alt, shift, and cmd+clicks on a favgroup in the favgroup dialog" do
      @favgroup = create(:favorite_group, creator: @user)
      fast_signin @user
      visit post_path(@post)

      click_link "Add to fav group"
      # Record whether our click handler canceled the click, then cancel it, since browsers do different things with it.
      page.execute_script("window.addEventListener('click', e => { window.clickCanceled = e.defaultPrevented; e.preventDefault(); })")
      find("a.add-to-favgroup").click(:alt)
      assert_equal false, page.evaluate_script("window.clickCanceled")

      find("a.add-to-favgroup").click(:shift)
      assert_equal false, page.evaluate_script("window.clickCanceled")

      find("a.add-to-favgroup").click(:meta)
      assert_equal false, page.evaluate_script("window.clickCanceled")
    end

    should "add the post to a favgroup with the number keys while the favgroup dialog is open" do
      @favgroup = create(:favorite_group, creator: @user)
      fast_signin @user
      visit post_path(@post)

      click_link "Add to fav group"
      assert_link @favgroup.pretty_name, href: favorite_group_path(@favgroup)

      send_global_key("1")
      assert_selector "#notice", text: "Added post to favorite group #{@favgroup.pretty_name}"
      assert_equal [@post.id], @favgroup.reload.post_ids
    end
  end
end
