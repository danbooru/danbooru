require "application_system_test_case"

class SignupSystemTest < ApplicationSystemTestCase
  run_in :chromium, :firefox, :webkit

  context "Signup page:" do
    context "with a captcha" do
      setup do
        stub_captcha
        record_csp_violations
      end

      should "solve the Cloudflare Turnstile challenge and sign up" do
        visit new_user_path

        wait_for_captcha
        assert_no_csp_violations

        fill_in "Username", with: "new_user"
        fill_in "Password", with: "password"
        fill_in "Confirm password", with: "password"
        click_button "Sign up"

        assert_no_link "Login"
        assert_equal(true, User.exists?(name: "new_user"))
      end
    end

    context "with a password" do
      should "not allow submitting a password confirmation that doesn't match" do
        visit new_user_path

        fill_in "Username", with: "new_user"
        fill_in "Password", with: "password"
        fill_in "Confirm password", with: "passwork"
        find_field("Confirm password").send_keys(:tab)

        assert_text "Passwords don't match"
        assert_button "Sign up", disabled: true

        fill_in "Confirm password", with: "password"

        assert_no_text "Passwords don't match"
        assert_button "Sign up", disabled: false
      end
    end

    context "with an email address" do
      setup do
        stub_captcha
      end

      should "not allow submitting an address without a TLD" do
        visit new_user_path
        wait_for_captcha

        fill_in "Username", with: "new_user"
        fill_in "Password", with: "password"
        fill_in "Confirm password", with: "password"
        fill_in "Email", with: "new-user@example"

        assert_button "Sign up", disabled: true
      end

      should "allow submitting a valid address containing hyphens" do
        visit new_user_path
        wait_for_captcha

        fill_in "Username", with: "new_user"
        fill_in "Password", with: "password"
        fill_in "Confirm password", with: "password"
        fill_in "Email", with: "new-user@my-site.example.com"

        assert_button "Sign up", disabled: false
      end
    end
  end
end
