require "test_helper"

class SourceDataComponentTest < ViewComponent::TestCase
  context "The SourceDataComponent" do
    should "render with a nil source" do
      render_inline(SourceDataComponent.new(source: nil))

      assert_css(".source-data")
      assert_css(".source-data-fetch")
    end

    should "render with a real source" do
      artist = create(:artist, name: "test_artist")
      create(:artist_url, artist: artist, url: "https://www.pixiv.net/users/12345")
      source = Source::Extractor.find("https://www.pixiv.net/users/12345")

      render_inline(SourceDataComponent.new(source: source))

      assert_css(".source-data")
      assert_css(".source-data-content")
      assert_css("td a", text: "test_artist")
    end

    should "open the create new artist link in a new tab" do
      source = Source::Extractor.find("https://www.pixiv.net/users/12345")
      source.stubs(:artist_name).returns("new_artist")

      render_inline(SourceDataComponent.new(source: source))

      assert_css("td a[target=_blank]", text: "Create new artist")
    end

    should "pass the artist's names and URLs to the new artist page" do
      source = Source::Extractor.find("https://bsky.app/profile/mzmanjo.bsky.social/post/3l7sbtazthn23")

      render_inline(SourceDataComponent.new(source: source))

      url = page.find("td a", text: "Create new artist")[:href]
      assert_equal({
        "name" => "mzmanjo",
        "other_names_string" => "アンジョー mzmanjo",
        "url_string" => "https://bsky.app/profile/did:plc:4ix5icku4nehfgpkyhtrpto6\nhttps://bsky.app/profile/mzmanjo.bsky.social",
      }, Rack::Utils.parse_nested_query(URI(url).query)["artist"])
    end
  end
end
