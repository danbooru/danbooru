require "application_system_test_case"

class ApiKeysChromeTest < ChromeSystemTestCase
  context "The new API key page" do
    setup do
      @user = create(:user)
      fast_signin @user, reauthenticate: true
      visit new_user_api_key_path(@user)
    end

    should "select an endpoint's read actions when its Read checkbox is clicked" do
      find("input[aria-label='Read posts']").click
      click_button "Create"

      assert_current_path user_api_keys_path(@user)
      assert_equal(%w[posts:index posts:random posts:show posts:show_seq], @user.api_keys.last.permissions.sort)
    end

    should "select every read action when the Read-only button is clicked" do
      click_button "Read-only"
      click_button "Create"

      assert_current_path user_api_keys_path(@user)
      assert_equal(ApiKey.read_permissions.sort, @user.api_keys.last.permissions.sort)
    end

    should "select only the upload actions when the Upload button is clicked" do
      click_button "Upload"
      click_button "Create"

      assert_current_path user_api_keys_path(@user)
      assert_equal(ApiKey.presets["Upload"].sort, @user.api_keys.last.permissions.sort)
    end
  end
end
