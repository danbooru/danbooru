require "application_system_test_case"

class MediaAssetsSystemTest < ApplicationSystemTestCase
  run_in :chromium, :firefox

  context "The media asset page" do
    should "copy the asset's id when clicking Copy ID" do
      media_asset = create(:media_asset)
      visit media_asset_path(media_asset)

      assert_no_navigation do
        find(".popup-menu-button").click
        click_link "Copy ID"
      end

      assert_notice "Copied!"
      assert_clipboard "asset ##{media_asset.id}"
    end
  end
end
