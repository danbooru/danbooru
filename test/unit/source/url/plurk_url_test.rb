require "test_helper"

module Source::Tests::URL
  class PlurkUrlTest < ActiveSupport::TestCase
    context "Plurk URLs" do
      should be_image_url(
        "https://images.plurk.com/5wj6WD0r6y4rLN0DL3sqag.jpg",
        "https://images.plurk.com/mx_5wj6WD0r6y4rLN0DL3sqag.jpg",
      )

      should be_page_url(
        "https://www.plurk.com/p/om6zv4",
        "https://www.plurk.com/m/p/okxzae",
        "https://www.plurk.com/s/p/3frqa0mcw9",
      )

      should be_profile_url(
        "https://www.plurk.com/m/redeyehare",
        "https://www.plurk.com/m/redeyehare/fans",
        "https://www.plurk.com/u/ddks2923",
        "https://www.plurk.com/m/u/leiy1225",
        "https://www.plurk.com/s/u/salmonroe13",
        "https://www.plurk.com/redeyehare",
        "https://www.plurk.com/redeyehare/fans",
      )

      should_not be_profile_url(
        "https://www.plurk.com/search?q=blah",
      )

      should parse_url("https://www.plurk.com/m/p/okxzae?r=7590694648").into(response_id: "7590694648")
    end

    should parse_url("https://images.plurk.com/5wj6WD0r6y4rLN0DL3sqag.jpg").into(site_name: "Plurk")

    should parse_url("https://images.plurk.com/mx_5wj6WD0r6y4rLN0DL3sqag.jpg").into(image_id: "5wj6WD0r6y4rLN0DL3sqag")
    should parse_url("https://www.plurk.com/p/3fscrz09wq?r=630693629487611").into(page_url: "https://www.plurk.com/p/3fscrz09wq?r=630693629487611")
    should parse_url("https://www.plurk.com/p/om6zv4?r=1%23x%26y").into(page_url: "https://www.plurk.com/p/om6zv4")
  end
end
