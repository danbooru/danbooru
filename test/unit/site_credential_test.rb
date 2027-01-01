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

      should_not allow_values(nil, "no").for(:is_enabled).with_message("must be true or false")
    end

    should "be enabled and public by default" do
      assert_equal(true, SiteCredential.new.is_enabled)
      assert_equal(true, SiteCredential.new.is_public)
    end

    should "merge metadata with existing metadata when used successfully" do
      @credential.reload.success!(rate_limit: { TweetDetail: { remaining: 38 }})

      assert_equal({ "rate_limit" => { "TweetDetail" => { "remaining" => 38, "limit" => 300 }}}, @credential.reload.metadata)
    end

    should "count both uses when it's used again from an old copy" do
      credential = create(:site_credential)
      stale_credential = SiteCredential.find(credential.id)

      credential.success!(rate_limit: { a: 1 })
      stale_credential.success!(rate_limit: { b: 2 })

      assert_equal(2, credential.reload.usage_count)
      assert_equal({ "a" => 1, "b" => 2 }, credential.metadata["rate_limit"])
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

    should "not allow missing or unrecognized fields" do
      credential = build(:site_credential, site: "Pixiv", credential: { password: "foo" })

      assert_not(credential.valid?)
      assert_equal(["must include phpsessid", "contains unrecognized field 'password'"], credential.errors[:credential])
    end
  end

  context "SiteCredential.for_site" do
    should "return the enabled, public credentials for the site, least recently used first" do
      recent = create(:site_credential, last_used_at: 1.hour.ago)
      oldest = create(:site_credential, last_used_at: 1.day.ago)
      create(:site_credential, is_enabled: false)
      create(:site_credential, is_public: false)
      create(:site_credential, site: "Fantia", credential: { session_id: "foo" })

      assert_equal([oldest, recent], SiteCredential.for_site("Pixiv", default_credentials: nil))
    end

    should "use the default credentials instead of the database when they're configured" do
      create(:site_credential)
      credentials = SiteCredential.for_site("Pixiv", default_credentials: { phpsessid: "default" })

      assert_equal(1, credentials.size)
      assert_equal("default", credentials.first.credential["phpsessid"])
    end

    should "not save the default credentials when they're used" do
      credential = SiteCredential.for_site("Pixiv", default_credentials: { phpsessid: "default" }).first

      assert_no_difference("SiteCredential.count") do
        credential.success!
        credential.error!(:expired)
      end

      assert_equal("unknown", credential.status)
    end
  end
end
