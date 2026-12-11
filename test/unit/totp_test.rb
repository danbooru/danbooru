require "test_helper"

class TOTPTest < ActiveSupport::TestCase
  context "TOTP.generate_secret" do
    should "generate a 160-bit secret" do
      assert_match(/\A[A-Z2-7]{32}\z/, TOTP.generate_secret)
    end
  end
end
