require "application_system_test_case"

module TOTPSystemTests
  SECRET = "ABCDEFGHIJKLMNOPQRSTUVWXYZ234567"

  def self.included(base)
    base.class_eval do
      context "The 2FA setup page" do
        setup do
          TOTP.stubs(:generate_secret).returns(SECRET)
          user = create(:user)
          record_csp_violations
          fast_signin user, reauthenticate: true
          visit edit_user_totp_path(user)
        end

        should "show the secret code when clicking the 'Can't scan the code?' link" do
          assert_no_navigation { click_link "Can't scan the code?" }
          assert_text "If you can't scan the QR code"
        end

        should "copy the secret code without spaces when clicking the copy icon" do
          click_link "Can't scan the code?"
          assert_no_navigation { click_link "Copy code" }

          assert_notice "Code copied to clipboard"
          assert_clipboard SECRET
          assert_no_csp_violations
        end

        should "select the whole secret code without spaces when double clicking it" do
          click_link "Can't scan the code?"
          find("#c-totp code span", text: "MNOP").double_click

          assert_equal SECRET, page.evaluate_script("window.getSelection().toString()")
        end
      end
    end
  end
end

class TOTPChromeTest < ChromeSystemTestCase
  include TOTPSystemTests
end

class TOTPFirefoxTest < FirefoxSystemTestCase
  include TOTPSystemTests
end
