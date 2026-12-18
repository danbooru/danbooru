require "application_system_test_case"

class NewsUpdateSystemTest < ApplicationSystemTestCase
  run_in :chromium, :firefox, :webkit

  context "A news update" do
    should "be hidden when closed, and stay hidden on later page loads" do
      create(:news_update, message: "Site notice")
      visit posts_path

      assert_visible "#news-updates", text: "Site notice"

      assert_no_navigation { find("#news-updates a").click }
      assert_hidden "#news-updates"

      visit posts_path
      assert_no_selector "#news-updates"
    end

    should "refresh the page when undeleted" do
      news_update = create(:news_update, is_deleted: true)
      fast_signin create(:admin_user)
      visit news_updates_path

      click_and_accept_confirm(find_link("Undelete"), "Are you sure you want to undelete this news update?")

      assert_link "Delete", exact: true
      assert_equal(false, news_update.reload.is_deleted?)
    end
  end
end
