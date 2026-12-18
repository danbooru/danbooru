require "application_system_test_case"

class SavedSearchesSystemTest < ApplicationSystemTestCase
  run_in :chromium, :firefox, :webkit

  context "Saved searches:" do
    should "delete a saved search from the saved searches page" do
      user = create(:user)
      saved_search = create(:saved_search, user: user, query: "solo")
      fast_signin user
      visit saved_searches_path

      accept_confirm do
        within("#saved-search-#{saved_search.id}") { click_link "delete" }
      end

      assert_notice "Search 'solo' was deleted"
      assert_no_selector "#saved-search-#{saved_search.id}"
      assert_not SavedSearch.exists?(saved_search.id)
    end
  end
end
