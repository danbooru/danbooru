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

    should "render only the original tab when there is no translation" do
      render_commentary(create(:artist_commentary, original_title: "orig title", original_description: "orig desc", translated_title: "", translated_description: ""))

      assert_css(".tab-list .tab", count: 1)
      assert_css(".tab-list .tab.active-tab", text: "Original Commentary")
      assert_css(".tab-panel.original-artist-commentary.active-tab h3", text: "orig title")
      assert_css(".tab-panel.original-artist-commentary.active-tab .prose", text: "orig desc")
    end

    should "render only the translated tab when there is no original" do
      render_commentary(create(:artist_commentary, original_title: "", original_description: "", translated_title: "trans title", translated_description: "trans desc"))

      assert_css(".tab-list .tab", count: 1)
      assert_css(".tab-list .tab.active-tab", text: "Translated Commentary")
      assert_css(".tab-panel.translated-artist-commentary.active-tab h3", text: "trans title")
      assert_css(".tab-panel.translated-artist-commentary.active-tab .prose", text: "trans desc")
    end

    should "render both tabs, with the translation active, when both are present" do
      render_commentary(create(:artist_commentary, original_title: "orig title", original_description: "orig desc", translated_title: "trans title", translated_description: "trans desc"))

      assert_css(".tab-list .tab:not(.active-tab)", text: "Original Commentary")
      assert_css(".tab-list .tab.active-tab", text: "Translated Commentary")
      assert_css(".tab-panel.original-artist-commentary:not(.active-tab) h3", text: "orig title")
      assert_css(".tab-panel.translated-artist-commentary.active-tab h3", text: "trans title")
      assert_css(".tab-panel.translated-artist-commentary.active-tab .prose", text: "trans desc")
    end

    should "fall back to the original title and description when only part of the commentary is translated" do
      render_commentary(create(:artist_commentary, original_title: "orig title", original_description: "orig desc", translated_title: "", translated_description: "trans desc"))

      assert_css(".tab-panel.translated-artist-commentary h3 .inactive", text: "orig title")
      assert_css(".tab-panel.translated-artist-commentary .prose:not(.inactive)", text: "trans desc")
    end

    should "fall back to the original description when only the title is translated" do
      render_commentary(create(:artist_commentary, original_title: "orig title", original_description: "orig desc", translated_title: "trans title", translated_description: ""))

      assert_css(".tab-panel.translated-artist-commentary h3 .prose:not(.inactive)", text: "trans title")
      assert_css(".tab-panel.translated-artist-commentary div.prose.inactive", text: "orig desc")
    end

    should "format the commentary as DText" do
      render_commentary(create(:artist_commentary, original_title: "", original_description: "[b]bold[/b] <script>alert(1)</script>", translated_title: "", translated_description: ""))

      assert_css(".tab-panel.original-artist-commentary strong", text: "bold")
      assert_no_css("script")
    end
  end
end
