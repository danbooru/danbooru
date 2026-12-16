require "application_system_test_case"

class MediaAssetsSystemTest < ApplicationSystemTestCase
  run_in :chromium, :firefox, :webkit

  # Click with the mouse, because Capybara's `click` can scroll the page itself to bring the whole element into view.
  def click_without_scrolling(element)
    x, y = element.evaluate_script("(r => [r.x + r.width / 2, r.y + r.height / 2])(this.getBoundingClientRect())")
    page.driver.with_playwright_page { |playwright_page| playwright_page.mouse.click(x, y) }
  end

  context "The media asset page" do
    should "copy the asset's id when clicking Copy ID" do
      skip_without_clipboard

      media_asset = create(:media_asset)
      visit media_asset_path(media_asset)

      assert_no_navigation do
        find(".popup-menu-button").click
        click_link "Copy ID"
      end

      assert_notice "Copied!"
      assert_clipboard "asset ##{media_asset.id}"
    end

    should "wrap long AI tag names" do
      ai_tag = create(:ai_tag, tag: create(:tag, name: "a" * 150))
      visit media_asset_path(ai_tag.media_asset)

      assert_link ai_tag.name
      assert_equal false, find(".media-asset-sidebar").evaluate_script("this.scrollWidth > this.clientWidth")
    end

    should "zoom in and out when clicking an image" do
      media_asset = create(:post_with_file, filename: "jpg/test.jpg").media_asset
      page.current_window.resize_to(1024, 300)
      visit media_asset_path(media_asset)

      find("img.media-asset-image.cursor-zoom-in").click
      assert_selector ".media-asset-zoom-level", text: "100%", exact_text: true

      find("img.media-asset-image.cursor-zoom-out").click
      assert_selector "img.media-asset-image.cursor-zoom-in"
    end

    should "not scroll the page when clicking a video or its controls" do
      media_asset = create(:post_with_file, filename: "webm/test-512x512.webm").media_asset
      page.current_window.resize_to(390, 700)
      visit media_asset_path(media_asset)
      # Start muted, because browsers only autoplay unmuted videos after the user has interacted with the page.
      page.execute_script("localStorage.setItem('video.muted', 'true')")
      refresh
      assert_selector ".video-component[data-state='ready']"

      page.execute_script("window.scrollTo(0, 100)")
      assert_equal 100, page.evaluate_script("window.scrollY")

      # Wait for autoplay to start, so it doesn't start playing again right after the click pauses the video.
      assert_selector ".video-component[data-paused='false']"
      click_without_scrolling(find(".video-component video"))
      assert_selector ".video-component[data-paused='true']"
      assert_equal 100, page.evaluate_script("window.scrollY")

      click_without_scrolling(find(".video-component .video-slider"))
      assert_equal 100, page.evaluate_script("window.scrollY")
    end
  end
end
