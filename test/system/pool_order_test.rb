require "application_system_test_case"

class PoolOrderSystemTest < ApplicationSystemTestCase
  run_in :chromium, :firefox, :webkit

  context "The pool order page" do
    should "save the new order after dragging a post" do
      user = create(:user)
      posts = create_list(:post, 3)
      pool = as(user) { create(:pool, post_ids: posts.map(&:id)) }
      fast_signin user
      visit edit_pool_order_path(pool)
      find("#sortable li:last-child").drag_to(find("#sortable li:first-child"))
      page.driver.with_playwright_page { |playwright_page| playwright_page.expect_navigation { click_button "Update" } }

      assert_equal([posts[0].id, posts[2].id, posts[1].id], pool.reload.post_ids)
    end

    should "show an error and allow retrying when saving the order fails" do
      user = create(:user)
      pool = as(user) { create(:pool, post_ids: [create(:post).id]) }
      fast_signin user
      visit edit_pool_order_path(pool)
      stub_browser_request("**/pools/*", status: 429, body: "")
      click_button "Update"

      assert_notice "Couldn't save the order. Try again."
      assert_selector "#ordering-form input[type=submit]:not([disabled])"
    end

    should "show an error when a post was removed from a deleted pool after the page was loaded" do
      user = create(:user)
      posts = as(user) { create_list(:post, 2) }
      pool = as(user) { create(:pool, post_ids: posts.map(&:id), is_deleted: true) }
      fast_signin user
      visit edit_pool_order_path(pool)
      as(user) { pool.update!(post_ids: [posts.first.id]) }
      click_button "Update"

      assert_notice "You can't add posts to a deleted pool"
      assert_equal([posts.first.id], pool.reload.post_ids)
    end
  end
end
