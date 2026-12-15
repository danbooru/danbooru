require "application_system_test_case"

class PoolOrderSystemTest < ApplicationSystemTestCase
  run_in :chromium, :firefox

  context "The pool order page" do
    should "show an error and allow retrying when saving the order fails" do
      user = create(:user)
      pool = as(user) { create(:pool, post_ids: [create(:post).id]) }
      fast_signin user
      visit edit_pool_order_path(pool)
      page.driver.with_playwright_page do |playwright_page|
        playwright_page.route("**/pools/*", ->(route, _request) { route.fulfill(status: 429, body: "") })
      end
      click_button "Update"

      assert_notice "Couldn't save the order. Try again."
      assert_selector "#ordering-form input[type=submit]:not([disabled])"
    end
  end
end
