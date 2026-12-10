require "application_system_test_case"

class PostSystemTest < ApplicationSystemTestCase
  run_in :chromium, :firefox

  setup do
    @user = create(:user, created_at: 1.month.ago)
    @post = create(:post, tag_string: "1girl solo", source: "https://example.com/image.jpg")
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

      tags = find_field("post_tag_string").value.split
      assert_includes tags, "1girl"
      assert_includes tags, "solo"

      assert_field "post_source", with: "https://example.com/image.jpg"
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

class PostWebkitSystemTest < ApplicationSystemTestCase
  run_in :webkit

  should "scroll to the tag box when opening the edit tab" do
    user = create(:user, created_at: 1.month.ago)
    post = create(:post, tag_string: (1..300).map { |i| "tag_#{i}" }.join(" "), source: "https://example.com/image.jpg")

    fast_signin user
    visit post_path(post)
    # The page can finish loading before the ready handlers have bound the edit tab's click handler.
    page.driver.with_playwright_page { |playwright_page| playwright_page.wait_for_function("() => window.Alpine._initialized", timeout: 15_000) }
    page.execute_script("document.querySelector('#side-edit-link').click()")

    assert_selector ".source-data:not(.loading) .source-data-content", wait: 15
    rect = page.evaluate_script("document.querySelector('#post_tag_string').getBoundingClientRect().toJSON()")
    assert_operator rect["top"], :>=, 0
    assert_operator rect["bottom"], :<=, page.evaluate_script("window.innerHeight")
  end
end
