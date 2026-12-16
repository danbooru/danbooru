require "test_helper"

class ArtistCommentaryComponentTest < ViewComponent::TestCase
  def render_commentary(artist_commentary)
    render_inline(ArtistCommentaryComponent.new(artist_commentary: artist_commentary))
  end

  context "The ArtistCommentaryComponent" do
    should "render nothing when the post has no commentary" do
      render_commentary(nil)

      assert_no_css(".artist-commentary-component")
    end

    should "render nothing when the commentary is blank" do
      render_commentary(create(:artist_commentary, original_title: "", original_description: "", translated_title: "", translated_description: ""))

      assert_no_css(".artist-commentary-component")
    end

    should "render only the original commentary when there is no translation" do
      render_commentary(create(:artist_commentary, original_title: "orig title", original_description: "orig desc", translated_title: "", translated_description: ""))

      assert_css(".commentary-sections li b", text: "Original")
      assert_no_css(".commentary-sections a")
      assert_css(".original-artist-commentary h3", text: "orig title")
      assert_css(".original-artist-commentary .prose", text: "orig desc")
      assert_no_css(".original-artist-commentary[x-cloak]")
      assert_no_css(".translated-artist-commentary")
    end

    should "render only the translated commentary when there is no original" do
      render_commentary(create(:artist_commentary, original_title: "", original_description: "", translated_title: "trans title", translated_description: "trans desc"))

      assert_css(".commentary-sections li b", text: "Translated")
      assert_no_css(".commentary-sections a")
      assert_css(".translated-artist-commentary h3", text: "trans title")
      assert_css(".translated-artist-commentary .prose", text: "trans desc")
      assert_no_css(".original-artist-commentary")
    end

    should "render both commentaries, with the original hidden, when both are present" do
      render_commentary(create(:artist_commentary, original_title: "orig title", original_description: "orig desc", translated_title: "trans title", translated_description: "trans desc"))

      assert_css(".commentary-sections li a", text: "Original")
      assert_css(".commentary-sections li.active a", text: "Translated")
      assert_css(".original-artist-commentary[x-cloak] h3", text: "orig title")
      assert_css(".translated-artist-commentary:not([x-cloak]) h3", text: "trans title")
      assert_css(".translated-artist-commentary .prose", text: "trans desc")
    end

    should "fall back to the original title and description when only part of the commentary is translated" do
      render_commentary(create(:artist_commentary, original_title: "orig title", original_description: "orig desc", translated_title: "", translated_description: "trans desc"))

      assert_css(".translated-artist-commentary h3 .inactive", text: "orig title")
      assert_css(".translated-artist-commentary .prose:not(.inactive)", text: "trans desc")
    end

    should "format the commentary as DText" do
      render_commentary(create(:artist_commentary, original_title: "", original_description: "[b]bold[/b] <script>alert(1)</script>", translated_title: "", translated_description: ""))

      assert_css(".original-artist-commentary strong", text: "bold")
      assert_no_css("script")
    end
  end
end
