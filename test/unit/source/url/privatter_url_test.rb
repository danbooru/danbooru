require "test_helper"

module Source::Tests::URL
  class PrivatterUrlTest < ActiveSupport::TestCase
    context "Privatter URLs" do
      should be_image_url(
        "https://d2pqhom6oey9wx.cloudfront.net/img_original/6501563076473624f29c22.png",
      )

      should be_page_url(
        "https://privatter.net/p/8037485/",
        "https://privatter.net/i/29851",
      )

      should be_profile_url(
        "https://privatter.net/u/yakko_ss",
        "https://privatter.net/u/GLK_Sier",
      )

      should parse_url("https://d2pqhom6oey9wx.cloudfront.net/img_resize/6501563076473624f29c22.png").into(full_image_url: "https://d2pqhom6oey9wx.cloudfront.net/img_original/6501563076473624f29c22.png")
      should parse_url("https://privatter.net/i/7184521").into(full_image_url: nil, profile_url: nil)
      should parse_url("https://privatter.net/about").into(page_url: nil, profile_url: nil, bad_source?: true)
    end

    should parse_url("https://d2pqhom6oey9wx.cloudfront.net/img_original/6501563076473624f29c22.png").into(site_name: "Privatter")
    should_not parse_url("https://d1234.cloudfront.net/img_original/6501563076473624f29c22.png").into(site_name: "Privatter")
  end
end
