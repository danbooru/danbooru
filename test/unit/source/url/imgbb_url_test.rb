require "test_helper"

module Source::Tests::URL
  class ImgbbUrlTest < ActiveSupport::TestCase
    context "ImgBB URLs" do
      should be_profile_url(
        "https://meliach.imgbb.com",
        "https://meliach.imgbb.com/albums",
      )

      should parse_url("https://imgbb.com/upload").into(page_url: nil, profile_url: nil, bad_source?: true)
    end

    should parse_url("https://meliach.imgbb.com").into(site_name: "ImgBB")
  end
end
