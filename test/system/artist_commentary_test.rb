require "application_system_test_case"

class ArtistCommentarySystemTest < ApplicationSystemTestCase
  run_in :chromium, :firefox, :webkit

  context "The artist commentary on the post page" do
    should "switch between the original and translated commentary" do
      post = create(:post)
      create(:artist_commentary, post: post, original_title: "orig title", original_description: "orig desc", translated_title: "trans title", translated_description: "trans desc")
      visit post_path(post)

      assert_visible ".tab-panel.translated-artist-commentary", text: "trans desc"
      assert_hidden ".tab-panel.original-artist-commentary"

      assert_no_navigation { click_link "Original Commentary" }

      assert_visible ".tab-panel.original-artist-commentary", text: "orig desc"
      assert_hidden ".tab-panel.translated-artist-commentary"
      assert_css ".artist-commentary-component .tab.active-tab", text: "Original Commentary", count: 1

      assert_no_navigation { click_link "Translated Commentary" }

      assert_visible ".tab-panel.translated-artist-commentary", text: "trans desc"
      assert_hidden ".tab-panel.original-artist-commentary"
      assert_css ".artist-commentary-component .tab.active-tab", text: "Translated Commentary", count: 1
    end

    should "show an error when the commentary can't be saved" do
      post = create(:post)
      fast_signin create(:user)
      visit post_path(post)

      click_link "Add commentary"
      within("dialog") do
        fill_in "artist_commentary_original_title", with: "x" * 601
        click_button "Create"
      end

      assert_notice "Original title is too long (maximum is 600 characters)"
    end

    should "copy a commentary and stay open when Ctrl+Enter is pressed in the Copy from field" do
      other_post = create(:post)
      create(:artist_commentary, post: other_post, original_title: "copied title")
      post = create(:post)
      fast_signin create(:user)
      visit post_path(post)

      click_link "Add commentary"
      within("dialog") do
        select "Post", from: "commentary_source_type"
        fill_in "commentary_post_id", with: other_post.id
        find_field("commentary_post_id").send_keys([mod_key, :enter])

        assert_field "artist_commentary_original_title", with: "copied title"
      end

      assert_selector "dialog", count: 1
      assert_nil post.reload.artist_commentary
    end
  end
end
