require "application_system_test_case"

class ErrorPageSystemTest < ApplicationSystemTestCase
  run_in :chromium, :firefox, :webkit

  context "An error page opened without a referrer" do
    should "return to the previous page when clicking the return link" do
      visit tags_path
      visit "/does_not_exist"
      click_link "Return to previous page"

      assert_current_path tags_path
    end
  end
end
