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
  end
end
