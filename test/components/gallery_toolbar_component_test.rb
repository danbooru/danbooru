require "test_helper"

class GalleryToolbarComponentTest < ViewComponent::TestCase
  def render_toolbar(**options)
    with_request_url("/uploads") do
      render_inline(GalleryToolbarComponent.new(preview_size: "180", **options)) do |toolbar|
        toolbar.with_tab("All", "/uploads", active: true)
        toolbar.with_tab("Posted", "/uploads?search[is_posted]=true")
      end
    end
  end

  context "The GalleryToolbarComponent" do
    should "show the tabs and the size menu" do
      render_toolbar

      assert_css("a.tab", count: 2)
      assert_css("a.tab.active-tab[href='/uploads']", text: "All", count: 1)
      assert_css("a.tab:not(.active-tab)", text: "Posted")
      assert_css(".preview-size-menu")
    end

    should "link to the other view from the gallery" do
      render_toolbar(mode: "gallery", alternate_mode: "table")

      assert_css("a[title='Table'][href='/uploads?mode=table']")
      assert_no_css("a[title='Gallery']")
    end

    should "link back to the gallery from the other view" do
      render_toolbar(mode: "table", alternate_mode: "table")

      assert_css("a[title='Gallery'][href='/uploads']")
      assert_no_css("a[title='Table']")
    end
  end
end
