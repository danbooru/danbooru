require "test_helper"

module Source::Tests::URL
  class AniftyUrlTest < ActiveSupport::TestCase
    context "Anifty URLs" do
      should be_image_url(
        "https://anifty.imgix.net/creation/0x961d09077b4a9f7a27f6b7ee78cb4c26f0e72c18/20d5ce5b5163a71258e1d0ee152a0347bf40c7da.png?w=660&h=660&fit=crop&crop=focalpoint&fp-x=0.76&fp-y=0.5&fp-z=1&auto=compress",
        "https://storage.googleapis.com/anifty-media/creation/0x961d09077b4a9f7a27f6b7ee78cb4c26f0e72c18/20d5ce5b5163a71258e1d0ee152a0347bf40c7da.png",
      )

      should be_profile_url(
        "https://anifty.jp/@hightree",
        "https://anifty.jp/ja/@hightree",
      )

      should be_page_url(
        "https://anifty.jp/creations/373",
        "https://anifty.jp/zh-Hant/creations/373",
      )

      should parse_url("https://anifty.imgix.net/creation/0x961d09077b4a9f7a27f6b7ee78cb4c26f0e72c18/20d5ce5b5163a71258e1d0ee152a0347bf40c7da.png?w=660").into(full_image_url: "https://storage.googleapis.com/anifty-media/creation/0x961d09077b4a9f7a27f6b7ee78cb4c26f0e72c18/20d5ce5b5163a71258e1d0ee152a0347bf40c7da.png")
      should parse_url("https://anifty.jp/creations/373").into(full_image_url: nil, profile_url: nil)
      should parse_url("https://anifty.jp/").into(page_url: nil, profile_url: nil)
    end

    should parse_url("https://anifty.imgix.net/creation/0x961d09077b4a9f7a27f6b7ee78cb4c26f0e72c18/20d5ce5b5163a71258e1d0ee152a0347bf40c7da.png?w=660&h=660&fit=crop&crop=focalpoint&fp-x=0.76&fp-y=0.5&fp-z=1&auto=compress").into(site_name: "Anifty")
  end
end
