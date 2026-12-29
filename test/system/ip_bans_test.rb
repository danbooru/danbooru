require "application_system_test_case"

class IpBansSystemTest < ApplicationSystemTestCase
  run_in :chromium, :firefox, :webkit

  context "The IP bans page" do
    setup do
      @ip_ban = create(:ip_ban)
      @mod = create(:moderator_user)
      fast_signin @mod, reauthenticate: true
      visit ip_bans_path
    end

    should "delete and undelete IP bans" do
      click_and_accept_confirm(find_link("Delete", exact: true), "Are you sure you want to remove this IP ban?")
      assert_link "Undelete"
      assert_equal(true, @ip_ban.reload.is_deleted?)

      click_and_accept_confirm(find_link("Undelete"), "Are you sure you want to undelete this IP ban?")
      assert_link "Delete", exact: true
      assert_equal(false, @ip_ban.reload.is_deleted?)
    end

    should "ask for the password when deleting an IP ban after the last confirmation expires" do
      # Log in again without confirming the password.
      fast_signin @mod

      click_and_accept_confirm(find_link("Delete", exact: true), "Are you sure you want to remove this IP ban?")
      fill_in "Password", with: @mod.password
      click_button "Continue"

      assert_current_path ip_bans_path(search: { id: @ip_ban.id })
      assert_equal(false, @ip_ban.reload.is_deleted?)
      assert_link "Delete", exact: true
    end
  end
end
