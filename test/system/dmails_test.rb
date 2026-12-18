require "application_system_test_case"

class DmailsSystemTest < ApplicationSystemTestCase
  run_in :chromium, :firefox, :webkit

  context "Dmails:" do
    should "copy the share link to the clipboard when clicking Share" do
      skip_without_clipboard

      user = create(:user)
      dmail = create(:dmail, owner: user, to: user)
      fast_signin user
      visit dmail_path(dmail)

      assert_no_navigation { click_link "Share" }

      assert_notice "Share link copied to clipboard"
      assert_clipboard(/#{Regexp.escape(dmail_path(dmail, key: dmail.key))}\z/)
    end

    should "open the share link in a new tab without copying it when Share is ctrl+clicked" do
      user = create(:user)
      dmail = create(:dmail, owner: user, to: user)
      fast_signin user
      visit dmail_path(dmail)

      new_window = window_opened_by { find_link("Share").click(:control) }

      within_window(new_window) { assert_current_path dmail_path(dmail, key: dmail.key) }
      assert_no_text "Share link copied to clipboard"
    end
  end
end
