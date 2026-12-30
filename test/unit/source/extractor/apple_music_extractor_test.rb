require "test_helper"

module Source::Tests::Extractor
  class AppleMusicExtractorTest < ActiveSupport::ExtractorTestCase
    context "An Apple Music album page" do
      strategy_should_work(
        "https://music.apple.com/jp/album/mágico-catástrofe-digital-edition/1503302894",
        image_urls: %w[https://a1.mzstatic.com/us/r1000/0/Music113/v4/9e/22/c2/9e22c2fb-ef9c-b79b-7417-8bc714b85e51/4580547326338.jpg],
        page_url: "https://music.apple.com/jp/album/mágico-catástrofe-digital-edition/1503302894",
        profile_url: nil,
        profile_urls: [],
        display_name: nil,
        username: nil,
        published_at: nil,
        updated_at: nil,
        tags: [],
        dtext_artist_commentary_title: "マジコカタストロフィ - Digital Edition",
        dtext_artist_commentary_desc: "",
      )
    end

    context "A slugless Apple Music album page" do
      strategy_should_work(
        "https://music.apple.com/jp/album/1503302894",
        image_urls: %w[https://a1.mzstatic.com/us/r1000/0/Music113/v4/9e/22/c2/9e22c2fb-ef9c-b79b-7417-8bc714b85e51/4580547326338.jpg],
        page_url: "https://music.apple.com/jp/album/1503302894",
        profile_url: nil,
        profile_urls: [],
        display_name: nil,
        username: nil,
        published_at: nil,
        updated_at: nil,
        tags: [],
        dtext_artist_commentary_title: "マジコカタストロフィ - Digital Edition",
        dtext_artist_commentary_desc: "",
      )
    end

    context "A slugless countryless Apple Music album page" do
      strategy_should_work(
        "https://music.apple.com/album/1742535680",
        image_urls: %w[https://a1.mzstatic.com/us/r1000/0/Music221/v4/1b/e7/ac/1be7accb-63a2-b95f-ad85-50bc6a60ee92/0198448234047_cover.jpg],
        page_url: "https://music.apple.com/album/1742535680",
        profile_url: nil,
        profile_urls: [],
        display_name: nil,
        username: nil,
        published_at: nil,
        updated_at: nil,
        tags: [],
        dtext_artist_commentary_title: "Grown-Up's Paradise - Single",
        dtext_artist_commentary_desc: "",
      )
    end

    context "An Apple Music thumbnail in a source folder" do
      strategy_should_work(
        "https://is1-ssl.mzstatic.com/image/thumb/Features211/v4/ac/b7/b6/acb7b694-c395-0569-2a80-f295508f6e5f/source/580x326mv.webp",
        image_urls: %w[https://a1.mzstatic.com/us/r1000/0/Features211/v4/ac/b7/b6/acb7b694-c395-0569-2a80-f295508f6e5f/source],
        media_files: [{ file_size: 374_535 }],
        page_url: nil,
        profile_url: nil,
        profile_urls: [],
        display_name: nil,
        username: nil,
        published_at: nil,
        updated_at: nil,
        tags: [],
        dtext_artist_commentary_title: "",
        dtext_artist_commentary_desc: "",
      )
    end

    context "A malformed Apple Music thumbnail" do
      strategy_should_work(
        "https://is1-ssl.mzstatic.com/image/thumb/Music113",
        image_urls: %w[https://is1-ssl.mzstatic.com/image/thumb/Music113],
        page_url: nil,
        profile_url: nil,
        profile_urls: [],
        display_name: nil,
        username: nil,
        published_at: nil,
        updated_at: nil,
        tags: [],
        dtext_artist_commentary_title: "",
        dtext_artist_commentary_desc: "",
      )
    end

    context "A deleted or nonexistent Apple Music album page" do
      strategy_should_work(
        "https://music.apple.com/jp/album/1",
        deleted: true,
        image_urls: [],
        page_url: "https://music.apple.com/jp/album/1",
        profile_url: nil,
        profile_urls: [],
        display_name: nil,
        username: nil,
        published_at: nil,
        updated_at: nil,
        tags: [],
        dtext_artist_commentary_title: "",
        dtext_artist_commentary_desc: "",
      )
    end

    context "A direct mzstatic image thumb URL with a referer" do
      strategy_should_work(
        "https://is1-ssl.mzstatic.com/image/thumb/Music113/v4/9e/22/c2/9e22c2fb-ef9c-b79b-7417-8bc714b85e51/4580547326338.jpg/296x296bb.webp",
        referer: "https://music.apple.com/jp/album/mágico-catástrofe-digital-edition/1503302894",
        image_urls: %w[https://a1.mzstatic.com/us/r1000/0/Music113/v4/9e/22/c2/9e22c2fb-ef9c-b79b-7417-8bc714b85e51/4580547326338.jpg],
        page_url: "https://music.apple.com/jp/album/mágico-catástrofe-digital-edition/1503302894",
        profile_url: nil,
        profile_urls: [],
        display_name: nil,
        username: nil,
        published_at: nil,
        updated_at: nil,
        tags: [],
        dtext_artist_commentary_title: "マジコカタストロフィ - Digital Edition",
        dtext_artist_commentary_desc: "",
      )
    end

    context "A direct mzstatic image thumb URL without a referer" do
      strategy_should_work(
        "https://is1-ssl.mzstatic.com/image/thumb/Music113/v4/9e/22/c2/9e22c2fb-ef9c-b79b-7417-8bc714b85e51/4580547326338.jpg/296x296bb.webp",
        image_urls: %w[https://a1.mzstatic.com/us/r1000/0/Music113/v4/9e/22/c2/9e22c2fb-ef9c-b79b-7417-8bc714b85e51/4580547326338.jpg],
        page_url: nil,
        profile_url: nil,
        profile_urls: [],
        display_name: nil,
        username: nil,
        published_at: nil,
        updated_at: nil,
        tags: [],
        dtext_artist_commentary_title: "",
        dtext_artist_commentary_desc: "",
      )
    end

    context "A direct mzstatic image URL without a referer" do
      strategy_should_work(
        "https://a1.mzstatic.com/us/r1000/0/Music113/v4/9e/22/c2/9e22c2fb-ef9c-b79b-7417-8bc714b85e51/4580547326338.jpg",
        image_urls: %w[https://a1.mzstatic.com/us/r1000/0/Music113/v4/9e/22/c2/9e22c2fb-ef9c-b79b-7417-8bc714b85e51/4580547326338.jpg],
        page_url: nil,
        profile_url: nil,
        profile_urls: [],
        display_name: nil,
        username: nil,
        published_at: nil,
        updated_at: nil,
        tags: [],
        dtext_artist_commentary_title: "",
        dtext_artist_commentary_desc: "",
      )
    end
  end
end
