require "test_helper"

class DtextLinkTest < ActiveSupport::TestCase
  def assert_links(expected, record)
    assert_equal(expected, record.dtext_links.reload.pluck(:link_type, :link_target).sort)
  end

  context "Saving DText" do
    should "only change the links that were added or removed" do
      user = create(:user)
      wiki_page = as(user) { create(:wiki_page, body: "[[touhou]] [[vocaloid]]") }
      touhou_link = wiki_page.dtext_links.find_by!(link_target: "touhou")

      as(user) { wiki_page.update!(body: "[[touhou]] [[kantai collection]]") }

      assert_links([%w[wiki_link kantai_collection], %w[wiki_link touhou]], wiki_page)
      assert_equal(touhou_link, wiki_page.dtext_links.find_by!(link_target: "touhou"))
    end

    should "remove the links when they're all removed from the text" do
      user = create(:user)
      wiki_page = as(user) { create(:wiki_page, body: "[[touhou]]") }
      as(user) { wiki_page.update!(body: "touhou") }

      assert_links([], wiki_page)
    end

    should "save long links that are the same after being truncated once" do
      url = "https://www.example.com/#{"a" * 3000}"
      wiki_page = build(:wiki_page, body: "#{url}b #{url}c").tap { it.save!(validate: false) }

      assert_links([["external_link", url.first(2048)]], wiki_page)
    end

    should "truncate long links with non-ASCII characters" do
      url = "https://www.example.com/#{("一".."鿿").first(1500).join}"
      wiki_page = build(:wiki_page, body: url).tap { it.save!(validate: false) }

      assert_equal(url.first(698), wiki_page.dtext_links.sole.link_target)
    end
  end
end
