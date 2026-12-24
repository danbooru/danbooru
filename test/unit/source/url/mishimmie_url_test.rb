require "test_helper"

module Source::Tests::URL
  class MishimmieUrlTest < ActiveSupport::TestCase
    context "Mishimmie URLs" do
      should parse_url("http://shimmie.katawa-shoujo.com/image/2740.png").into(
        page_url: "https://shimmie.katawa-shoujo.com/post/view/2740",
      )

      should parse_url("https://shimmie.katawa-shoujo.com/post/list").into(page_url: nil, bad_source?: true)
    end

    should parse_url("http://shimmie.katawa-shoujo.com/image/2740.png").into(site_name: "Mishimmie")
  end
end
