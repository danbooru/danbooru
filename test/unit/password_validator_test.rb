require "test_helper"

class PasswordValidatorTest < ActiveSupport::TestCase
  context "PasswordValidator" do
    context ".breached?" do
      setup do
        Danbooru.config.stubs(:pwned_passwords_enabled?).returns(true)
      end

      should "return true if the password has appeared in a data breach" do
        assert_equal(true, PasswordValidator.breached?("password"))
      end

      should "return false if the password hasn't appeared in a data breach" do
        # The hash starts with the same 5 characters as the hash of "password", so they share a saved response.
        assert_equal(false, PasswordValidator.breached?("unbreached password 373317"))
      end

      should "return false if the API returns an error" do
        stub_request(:get, "https://api.pwnedpasswords.com/range/5BAA6").to_return(status: 503)

        assert_equal(false, PasswordValidator.breached?("password"))
      end

      should "return false if the API times out" do
        stub_request(:get, "https://api.pwnedpasswords.com/range/5BAA6").to_timeout

        assert_equal(false, PasswordValidator.breached?("password"))
      end
    end
  end
end
