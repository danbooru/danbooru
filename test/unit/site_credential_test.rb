require "test_helper"

class SiteCredentialTest < ActiveSupport::TestCase
  context "A site credential" do
    setup do
      @credential = create(:site_credential, metadata: { rate_limit: { TweetDetail: { remaining: 281, limit: 300 }}})
    end

    context "during validation" do
      subject { build(:site_credential) }

      should define_enum_for(:status).with_prefix(:is).with_default(:unknown)
      should_not allow_value("bogus").for(:status)
      should_not allow_value("bogus").for(:site)
    end

    should "be enabled and public by default" do
      assert_equal(true, SiteCredential.new.is_enabled)
      assert_equal(true, SiteCredential.new.is_public)
    end

    should "merge metadata with existing metadata when used successfully" do
      @credential.reload.success!(rate_limit: { TweetDetail: { remaining: 38 }})

      assert_equal({ "rate_limit" => { "TweetDetail" => { "remaining" => 38, "limit" => 300 }}}, @credential.reload.metadata)
    end

    should "merge metadata with existing metadata when used unsuccessfully" do
      @credential.reload.error!(:rate_limited, rate_limit: { TweetDetail: { remaining: 0 }})

      assert_equal({ "rate_limit" => { "TweetDetail" => { "remaining" => 0, "limit" => 300 }}}, @credential.reload.metadata)
    end

    should "not allow a credential that isn't a string" do
      credential = build(:site_credential, site: "Pixiv", credential: { phpsessid: ["foo"] })

      assert_not(credential.valid?)
      assert_equal(["phpsessid must be a string"], credential.errors[:credential])
    end
  end
end
