require "test_helper"

class IconHelperTest < ActionView::TestCase
  # Avoid depending on the webpack asset manifest in this unit test.
  def asset_pack_path(_path)
    "/icons.svg"
  end

  context "svg_icon_tag" do
    should "hide decorative icons from assistive technology by default" do
      assert_includes upvote_icon, 'aria-hidden="true"'
    end

    should "allow callers to override aria-hidden" do
      assert_includes svg_icon_tag("upvote", "aria-hidden": false), 'aria-hidden="false"'
    end
  end
end
