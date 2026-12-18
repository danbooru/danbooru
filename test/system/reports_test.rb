require "application_system_test_case"

class ReportsSystemTest < ApplicationSystemTestCase
  run_in :chromium, :firefox, :webkit

  context "The posts report" do
    setup do
      fast_signin create(:user)
    end

    should "draw a chart without violating the Content-Security-Policy" do
      create(:post)
      record_csp_violations
      visit report_path("posts", search: { mode: "chart", period: "day" })

      assert_selector ".line-chart canvas"
      assert_no_csp_violations
    end

    should "set the start date to the first day when All Time is clicked" do
      create(:post, created_at: 3.years.ago)
      visit report_path("posts")

      assert_no_navigation { click_link "All Time" }
      assert_equal(3.years.ago.to_date.iso8601, find_field("search_from").value)
    end
  end
end
