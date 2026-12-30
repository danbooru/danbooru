require "test_helper"

class SeoHelperTest < ActionView::TestCase
  context "#json_ld_tag" do
    should "escape script tags in the data" do
      html = Nokogiri::HTML5.fragment(json_ld_tag({ name: "</script><b>x</b>" }))

      assert_equal(1, html.css("script").size)
      assert_equal(0, html.css("b").size)
      assert_equal("</script><b>x</b>", JSON.parse(html.at_css("script").text)["name"])
    end
  end
end
