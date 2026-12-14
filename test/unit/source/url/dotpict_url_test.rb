require "test_helper"

module Source::Tests::URL
  class DotpictUrlTest < ActiveSupport::TestCase
    context "Dotpict URLs" do
      should be_image_url(
        "https://img.dotpicko.net/thumbnail_work/2023/06/09/20/57/thumb_e45a20d18dbca13bb52ae7f01eaf2de4db1054886d358bea0f36acfb7c1ce667.png",
        "https://img.dotpicko.net/work/2023/06/09/20/57/e45a20d18dbca13bb52ae7f01eaf2de4db1054886d358bea0f36acfb7c1ce667.gif",
        "https://img.dotpicko.net/0a50367ceece3eb2dda17e2e9643486f4b4950e1677bfc061ecce3c7a71c5f20.png",
        "https://img.dotpicko.net/header_3bd62384fba07600a7247cb6093ad1ecd271adca72b8c15a5eb4263ca26c5ae2.png",
      )

      should be_page_url(
        "https://dotpict.net/works/4814277",
        "https://jumpanaatta.dotpict.net/works/5356301",
      )

      should be_profile_url(
        "https://dotpict.net/users/2011866",
        "https://dotpict.net/@your_moms_house",
        "https://jumpanaatta.dotpict.net",
        "https://www.dotpict.net",
      )

      should be_secondary_url(
        "https://dotpict.net/@your_moms_house",
        "https://jumpanaatta.dotpict.net",
        "https://www.dotpict.net",
      )

      should_not be_secondary_url(
        "https://dotpict.net/users/2011866",
      )
    end

    should parse_url("https://img.dotpicko.net/thumbnail_work/2023/06/09/20/57/thumb_e45a20d18dbca13bb52ae7f01eaf2de4db1054886d358bea0f36acfb7c1ce667.png").into(site_name: "Dotpict")

    should parse_url("https://img.dotpicko.net/thumbnail_work/2023/06/09/20/57/foo").into(candidate_full_image_urls: nil)

    should parse_url("https://jumpanaatta.dotpict.net/works/5356301").into(
      work_id: "5356301",
      page_url: "https://dotpict.net/works/5356301",
      profile_url: "https://dotpict.net/@jumpanaatta",
    )
    should parse_url("https://www.dotpict.net/works/5356301").into(
      work_id: "5356301",
      profile_url: "https://dotpict.net/@www",
    )
    should parse_url("https://dotpict.net/works/4814277").into(work_id: "4814277", profile_url: nil)
  end
end
