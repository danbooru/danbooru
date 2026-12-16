require "application_system_test_case"

class ArtistCommentarySystemTest < ApplicationSystemTestCase
  run_in :chromium, :firefox, :webkit

  context "The artist commentary on the post page" do
    should "switch between the original and translated commentary" do
      post = create(:post)
      create(:artist_commentary, post: post, original_title: "orig title", original_description: "orig desc", translated_title: "trans title", translated_description: "trans desc")
      visit post_path(post)

      assert_visible ".translated-artist-commentary", text: "trans desc"
      assert_hidden ".original-artist-commentary"

      assert_no_navigation { click_link "Original" }

      assert_visible ".original-artist-commentary", text: "orig desc"
      assert_hidden ".translated-artist-commentary"
      assert_css ".commentary-sections li.active", text: "Original", count: 1

      assert_no_navigation { click_link "Translated" }

      assert_visible ".translated-artist-commentary", text: "trans desc"
      assert_hidden ".original-artist-commentary"
      assert_css ".commentary-sections li.active", text: "Translated", count: 1
    end
  end
end
