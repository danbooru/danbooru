require "application_system_test_case"

class MediaAssetsSystemTest < ApplicationSystemTestCase
  run_in :chromium, :firefox, :webkit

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
  end
end
