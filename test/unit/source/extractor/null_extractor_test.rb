require "test_helper"

module Source::Tests::Extractor
  class NullExtractorTest < ActiveSupport::ExtractorTestCase
    context "An image from an unknown site" do
      strategy_should_work(
        "https://www.marv.jp/uploads/title/10787/6722f3b818ad4.jpg",
        image_urls: %w[https://www.marv.jp/uploads/title/10787/6722f3b818ad4.jpg],
        media_files: [{ file_size: 410_739 }],
        page_url: nil,
        profile_urls: [],
        display_name: nil,
        username: nil,
        tags: [],
        dtext_artist_commentary_title: nil,
        dtext_artist_commentary_desc: nil,
      )
    end

    context "A IP-based source" do
      strategy_should_work(
        "https://1.1.1.1/media/social-share.png",
        image_urls: %w[https://1.1.1.1/media/social-share.png],
        media_files: [{ file_size: 192_365 }],
        page_url: nil,
        profile_urls: %w[],
        display_name: nil,
        username: nil,
        tags: [],
        dtext_artist_commentary_title: nil,
        dtext_artist_commentary_desc: nil,
      )
    end

    context "A null source with a referer" do
      strategy_should_work(
        "https://httpbin.org/image/jpeg",
        referer: "https://discord.com/channels/1234567890/1234567890/1234567890",
        image_urls: %w[https://httpbin.org/image/jpeg],
        media_files: [{ file_size: 35_588 }],
        page_url: "https://discord.com/channels/1234567890/1234567890/1234567890",
        profile_urls: %w[],
        display_name: nil,
        username: nil,
        tags: [],
        dtext_artist_commentary_title: nil,
        dtext_artist_commentary_desc: nil,
      )
    end

    context "An image with a referer that isn't an HTML page" do
      should "ignore the referer" do
        response = HTTP::Response.new(status: 200, version: "1.1", headers: { "Content-Type": "application/json" }, body: "{}", request: nil)
        Danbooru::Http.any_instance.stubs(:request).returns(response)

        # These look like a Carrd image and a Misskey image on a custom domain.
        carrd = Source::Extractor.find("https://example.com/assets/images/image02.jpg", "https://example.com/#aboutme")
        misskey = Source::Extractor.find("https://example.com/files/webpublic-dcab49b3-4ad3-4455-aea0-28aa81ecca48", "https://example.com/notes/995ig09wop")

        assert_equal(["https://example.com/assets/images/image02.jpg"], carrd.image_urls)
        assert_equal(["https://example.com/files/webpublic-dcab49b3-4ad3-4455-aea0-28aa81ecca48"], misskey.image_urls)
      end
    end

    context "An extractor that gets a response it can't parse" do
      should "return nil from parsed_get" do
        response = HTTP::Response.new(status: 200, version: "1.1", headers: { "Content-Type": "text/xml" }, body: "<foo/>", request: nil)
        Danbooru::Http.any_instance.stubs(:request).returns(response)

        assert_nil(Source::Extractor.find("https://example.com/").parsed_get("https://example.com/"))
      end
    end

    context "A file:// source" do
      strategy_should_work(
        "file://image.jpg",
        image_urls: [],
        page_url: nil,
        profile_url: nil,
        tags: [],
        tag_name: nil,
        artist_name: nil,
        artist_commentary_title: nil,
        artist_commentary_desc: nil,
      )
    end
  end
end
