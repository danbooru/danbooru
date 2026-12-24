require "test_helper"

module Source::Tests::URL
  class DoujinantenaUrlTest < ActiveSupport::TestCase
    context "Doujinantena URLs" do
      should parse_url("http://sozai.doujinantena.com/contents_jpg/d6c39f09d435e32c221e4ef866eceba4/015.jpg").into(
        page_url: "http://doujinantena.com/page.php?id=d6c39f09d435e32c221e4ef866eceba4",
      )

      should parse_url("http://doujinantena.com/").into(page_url: nil, bad_source?: true)
    end

    should parse_url("http://sozai.doujinantena.com/contents_jpg/d6c39f09d435e32c221e4ef866eceba4/015.jpg").into(site_name: "Doujinantena")
  end
end
