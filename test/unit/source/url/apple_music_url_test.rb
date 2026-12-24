require "test_helper"

module Source::Tests::URL
  class AppleMusicUrlTest < ActiveSupport::TestCase
    context "Apple Music URLs" do
      should be_image_url(
        "https://is1-ssl.mzstatic.com/image/thumb/Music113/v4/9e/22/c2/9e22c2fb-ef9c-b79b-7417-8bc714b85e51/4580547326338.jpg/296x296bb.webp",
        "https://is1-ssl.mzstatic.com/image/thumb/Music113/v4/9e/22/c2/9e22c2fb-ef9c-b79b-7417-8bc714b85e51/4580547326338.jpg/10000x10000.png",
        "https://a1.mzstatic.com/us/r1000/0/Music113/v4/9e/22/c2/9e22c2fb-ef9c-b79b-7417-8bc714b85e51/4580547326338.jpg",
        "https://is1-ssl.mzstatic.com/image/thumb/Music113",
        "https://is1-ssl.mzstatic.com/image/thumb/",
      )

      should be_image_sample(
        "https://is1-ssl.mzstatic.com/image/thumb/Music113/v4/9e/22/c2/9e22c2fb-ef9c-b79b-7417-8bc714b85e51/4580547326338.jpg/296x296bb.webp",
        "https://is1-ssl.mzstatic.com/image/thumb/Music113/v4/9e/22/c2/9e22c2fb-ef9c-b79b-7417-8bc714b85e51/4580547326338.jpg/10000x10000.png",
        "https://is1-ssl.mzstatic.com/image/thumb/Features221/v4/cd/3d/11/cd3d1170-d972-2fda-0e5f-d2222f85b8d3/mzl.gxpkxsyd.jpg/190x190cc.webp",
        "https://is1-ssl.mzstatic.com/image/thumb/WNmTtyvl_DbiE8TEAhz_3A/9999x0w.png",
        "https://is1-ssl.mzstatic.com/image/thumb/Music126/v4/aa/bb/cc/uuid/296x296bb.webp",
        "http://is1.mzstatic.com/image/thumb/Music113/v4/9e/22/c2/9e22c2fb-ef9c-b79b-7417-8bc714b85e51/4580547326338.jpg/296x296bb.webp",
        "http://is1.mzstatic.com/image/thumb/WNmTtyvl_DbiE8TEAhz_3A/9999x0w.png",
      )

      should_not be_image_sample(
        "https://a1.mzstatic.com/us/r1000/0/Music113/v4/9e/22/c2/9e22c2fb-ef9c-b79b-7417-8bc714b85e51/4580547326338.jpg",
        "https://is1-ssl.mzstatic.com/image/thumb/WNmTtyvl_DbiE8TEAhz_3A/10000x10000w.png",
        "http://a1.mzstatic.com/us/r1000/0/Music113/v4/9e/22/c2/9e22c2fb-ef9c-b79b-7417-8bc714b85e51/4580547326338.jpg",
        "https://a1.mzstatic.com/us/r1000/0/Music113/v4/9e/22/c2/9e22c2fb-ef9c-b79b-7417-8bc714b85e51/4580547326338.jpg?foo=bar",
        "http://is1-ssl.mzstatic.com/image/thumb/WNmTtyvl_DbiE8TEAhz_3A/10000x10000w.png",
        "https://is1-ssl.mzstatic.com/image/thumb/Music113",
        "https://is1-ssl.mzstatic.com/image/thumb/",
        "https://music.apple.com/jp/album/1503302894",
      )

      should parse_url("https://is1-ssl.mzstatic.com/image/pf/Music113/v4/9e/22/c2/9e22c2fb-ef9c-b79b-7417-8bc714b85e51/4580547326338.jpg").into(image_sample?: nil)

      should be_page_url(
        "https://music.apple.com/jp/album/mágico-catástrofe-digital-edition/1503302894",
        "https://music.apple.com/jp/album/1503302894",
        "https://music.apple.com/jp/album/track-name/1503302894?i=1503302895",
        "https://music.apple.com/album/mágico-catástrofe-digital-edition/1503302894",
        "https://music.apple.com/album/1742535680",
      )

      should be_profile_url(
        "https://music.apple.com/us/artist/mori-calliope/1536368549",
        "https://itunes.apple.com/us/artist/mori-calliope/id153636854",
      )

      should parse_url("https://music.apple.com/jp/album/mágico-catástrofe-digital-edition/1503302894").into(
        site_name: "Apple Music",
        album_id: "1503302894",
        album_name: "mágico-catástrofe-digital-edition",
        country_code: "jp",
        page_url: "https://music.apple.com/jp/album/mágico-catástrofe-digital-edition/1503302894",
      )

      should parse_url("https://music.apple.com/jp/album/1503302894").into(
        site_name: "Apple Music",
        album_id: "1503302894",
        country_code: "jp",
        page_url: "https://music.apple.com/jp/album/1503302894",
      )

      should parse_url("https://music.apple.com/album/1503302894").into(
        site_name: "Apple Music",
        album_id: "1503302894",
        page_url: "https://music.apple.com/album/1503302894",
      )

      should parse_url("https://itunes.apple.com/jp/album/mágico-catástrofe-digital-edition/id1503302894").into(
        page_url: "https://music.apple.com/jp/album/mágico-catástrofe-digital-edition/1503302894",
      )

      should parse_url("https://music.apple.com/jp/album/track-name/1503302894?i=1503302895").into(
        album_id: "1503302894",
        page_url: "https://music.apple.com/jp/album/track-name/1503302894",
      )

      should parse_url("https://itunes.apple.com/us/artist/mori-calliope/id153636854").into(
        profile_url: "https://music.apple.com/us/artist/mori-calliope/153636854",
      )

      should parse_url("https://is2-ssl.mzstatic.com/image/thumb/Music113/v4/9e/22/c2/9e22c2fb-ef9c-b79b-7417-8bc714b85e51/4580547326338.jpg/296x296bb.webp").into(
        full_image_url: "https://a2.mzstatic.com/us/r1000/0/Music113/v4/9e/22/c2/9e22c2fb-ef9c-b79b-7417-8bc714b85e51/4580547326338.jpg",
      )

      should parse_url("http://is1.mzstatic.com/image/thumb/Music122/v4/24/b9/d6/24b9d60e-8cd3-0cb2-100a-3474cb8a57d5/source/3000x3000.jpg").into(
        full_image_url: "https://a1.mzstatic.com/us/r1000/0/Music122/v4/24/b9/d6/24b9d60e-8cd3-0cb2-100a-3474cb8a57d5/source",
      )

      should parse_url("https://a1.mzstatic.com/us/r1000/0/Music113/v4/9e/22/c2/9e22c2fb-ef9c-b79b-7417-8bc714b85e51/4580547326338.jpg").into(
        full_image_url: "https://a1.mzstatic.com/us/r1000/0/Music113/v4/9e/22/c2/9e22c2fb-ef9c-b79b-7417-8bc714b85e51/4580547326338.jpg",
      )

      should parse_url("https://is1-ssl.mzstatic.com/image/thumb/WNmTtyvl_DbiE8TEAhz_3A/9999x0w.png").into(
        full_image_url: "https://is1-ssl.mzstatic.com/image/thumb/WNmTtyvl_DbiE8TEAhz_3A/10000x10000w.png",
      )

      should parse_url("http://is1.mzstatic.com/image/thumb/WNmTtyvl_DbiE8TEAhz_3A/9999x0w.png").into(
        full_image_url: "https://is1-ssl.mzstatic.com/image/thumb/WNmTtyvl_DbiE8TEAhz_3A/10000x10000w.png",
      )

      should parse_url("http://is2.mzstatic.com/image/thumb/Music113/v4/9e/22/c2/9e22c2fb-ef9c-b79b-7417-8bc714b85e51/4580547326338.jpg/296x296bb.webp").into(
        full_image_url: "https://a2.mzstatic.com/us/r1000/0/Music113/v4/9e/22/c2/9e22c2fb-ef9c-b79b-7417-8bc714b85e51/4580547326338.jpg",
      )

      should be_bad_link(
        "https://is2-ssl.mzstatic.com/image/thumb/Music113/v4/9e/22/c2/9e22c2fb-ef9c-b79b-7417-8bc714b85e51/4580547326338.jpg/296x296bb.webp",
        "https://a1.mzstatic.com/us/r1000/0/Music113/v4/9e/22/c2/9e22c2fb-ef9c-b79b-7417-8bc714b85e51/4580547326338.jpg",
      )

      should be_bad_source(
        "https://music.apple.com/invalid",
        "https://music.apple.com/us/playlist/a-list-pop/pl.5ee8333dbe944d9f9151e97d92d1ead9",
        "https://music.apple.com/us/song/orpheus/1870255338",
      )

      should parse_url("https://music.apple.com/us/album/arknights-ep-05/1514347148").into(profile_url: nil)
    end

    should parse_url("https://a1.mzstatic.com/").into(full_image_url: nil)

    should parse_url("https://music.apple.com/us/album/abc").into(page_url: nil)
  end
end
