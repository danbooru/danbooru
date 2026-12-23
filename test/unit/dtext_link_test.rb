require "test_helper"

class DtextLinkTest < ActiveSupport::TestCase
  context "Saving DText" do
    should "truncate long links with non-ASCII characters" do
      url = "https://www.example.com/#{("一".."鿿").first(1500).join}"
      wiki_page = build(:wiki_page, body: url).tap { it.save!(validate: false) }

      assert_equal(url.first(698), wiki_page.dtext_links.sole.link_target)
    end
  end
end
