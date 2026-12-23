require "test_helper"

module Source::Tests::URL
  class YachiyoRoomUrlTest < ActiveSupport::TestCase
    context "Yachiyo's room URLs" do
      should be_image_url(
        "https://d3icawwrjcmhat.cloudfront.net/prod/oekaki/1774796101015-w8euiu.png",
        "https://d3icawwrjcmhat.cloudfront.net/prod/oekaki/1775314224027-0ql3na.png",
        "https://yachiyo-room.com/img/prod/oekaki/1774796101015-w8euiu.png",
      )

      should_not be_image_url(
        "https://d3icawwrjcmhat.cloudfront.net/prod/oekaki/not-a-timestamp.png",
        "https://yachiyo-room.com/img/prod/oekaki/1774796101015.png",
      )

      should parse_url("https://yachiyo-room.com/img/prod/oekaki/1774796101015-w8euiu.png").into(
        full_image_url: "https://yachiyo-room.com/img/prod/oekaki/1774796101015-w8euiu.png",
        image_hash: "w8euiu",
      )

      should parse_url("https://yachiyo-room.com/img/prod/oekaki/0123-abc.png").into(
        full_image_url: "https://yachiyo-room.com/img/prod/oekaki/0123-abc.png",
        timestamp: 123,
      )

      should be_page_url(
        "https://yachiyo-room.com/oekaki/1059",
        "https://yachiyo-room.com/oekaki/1433",
      )

      should be_profile_url(
        "https://yachiyo-room.com/gallery?name=んぽょ。",
        "https://yachiyo-room.com/gallery?name=んぽょ。&name_mode=exact",
        "https://yachiyo-room.com/gallery?name=んぽょ。&name_mode=exact&from=2026-01-22",
      )

      should parse_url("https://yachiyo-room.com/gallery?name=Me%20%26Nekomarumaru").into(
        artist_name: "Me &Nekomarumaru",
        profile_url: "https://yachiyo-room.com/gallery?name=Me%20%26Nekomarumaru",
      )

      should parse_url("https://yachiyo-room.com/gallery?name=%E3%82%AD%E3%82%B8%E4%B8%B8%23%E3%81%A8%E3%82%8A%E3%81%B1%E3%82%89%E3%81%A0%E3%81%84%E3%81%99%E3%80%9C").into(
        artist_name: "キジ丸#とりぱらだいす〜",
        profile_url: "https://yachiyo-room.com/gallery?name=キジ丸%23とりぱらだいす〜",
      )

      should parse_url("https://yachiyo-room.com/gallery?name=%82%A0").into(
        artist_name: "%82%A0",
        profile_url: "https://yachiyo-room.com/gallery?name=%82%A0",
      )

      should_not be_profile_url(
        "https://yachiyo-room.com/gallery?name=んぽょ。&name_mode=like",
        "https://yachiyo-room.com/gallery?name=んぽょ。&name_mode=like&from=2026-01-22",
      )

      should parse_url("https://yachiyo-room.com/gallery").into(full_image_url: nil, image_url?: false)
    end

    context "Malformed URLs" do
      should parse_url("https://yachiyo-room.com/oekaki/abc").into(page_url: nil)
    end
  end
end
