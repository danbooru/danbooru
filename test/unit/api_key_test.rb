require "test_helper"

class ApiKeyTest < ActiveSupport::TestCase
  def self.to_ips(ips)
    ips.map { |ip| Danbooru::IpAddress.parse(ip) }
  end

  context "ApiKey:" do
    context "During validation" do
      subject { build(:api_key) }

      context "of permissions" do
        should normalize_attribute(:permissions).from(["posts:index", " "]).to(["posts:index"])
        should normalize_attribute(:permissions).from(%w[posts:show posts:index posts:show]).to(%w[posts:show posts:index])

        should allow_value([]).for(:permissions)
        should allow_value(["posts:index"]).for(:permissions)
        should allow_value(["posts:index", "posts:show"]).for(:permissions)

        should_not allow_value(["blah"]).for(:permissions)
        should_not allow_value(["posts:blah"]).for(:permissions)
        should_not allow_value(["blah:index"]).for(:permissions)
        should_not allow_value(["api_keys:create"]).for(:permissions)

        should "allow every permission" do
          assert_equal(true, build(:api_key, permissions: ApiKey.permissions_list).valid?)
        end

        should "list each invalid permission when there are only a few" do
          api_key = build(:api_key, permissions: ApiKey.permissions_list + %w[a b c d e])

          assert_equal(false, api_key.valid?)
          assert_equal(%w[a b c d e].map { "can't allow invalid permission '#{it}'" }, api_key.errors[:permissions])
        end

        should "not list each invalid permission when there are many" do
          api_key = build(:api_key, permissions: 100.times.map { "#{it}x" })

          assert_equal(false, api_key.valid?)
          assert_equal(["has 100 invalid permissions"], api_key.errors[:permissions])
        end

        should "truncate long invalid permissions in the error message" do
          api_key = build(:api_key, permissions: ["x" * 1000])

          assert_equal(false, api_key.valid?)
          assert_equal(["can't allow invalid permission '#{"x" * 97}...'"], api_key.errors[:permissions])
        end
      end

      context "of IP addresses" do
        should normalize_attribute(:permitted_ip_addresses).from(%w[1.2.3.4 1.2.3.4/32]).to(to_ips(["1.2.3.4"]))
        should normalize_attribute(:permitted_ip_addresses).from(%w[5.6.7.8 1.2.3.4]).to(to_ips(["1.2.3.4", "5.6.7.8"]))
        should normalize_attribute(:permitted_ip_addresses).from(%w[1.2.3.4/16 5.6.7.8/24]).to(to_ips(["5.6.7.8/24", "1.2.3.4/16"]))
        should normalize_attribute(:permitted_ip_addresses).from(%w[1.2.3.4/24 1.2.3.4/24]).to(to_ips(["1.2.3.4/24"]))
        should normalize_attribute(:permitted_ip_addresses).from([nil, "1.2.3.4/16", "5.6.7.8/24"]).to(to_ips(["5.6.7.8/24", "1.2.3.4/16"]))
        should normalize_attribute(:permitted_ip_addresses).from([nil, "", " "]).to(to_ips([]))

        should allow_value([]).for(:permitted_ip_addresses)
        should allow_value(["1.2.3.4"]).for(:permitted_ip_addresses)
        should allow_value(["1.2.3.4/24"]).for(:permitted_ip_addresses)
        should allow_value(["2600::1"]).for(:permitted_ip_addresses)
        should allow_value(["2600::1/64"]).for(:permitted_ip_addresses)
        should allow_value(["2600::/48"]).for(:permitted_ip_addresses)
        should allow_value(["1.2.3.4", "2600::/64"]).for(:permitted_ip_addresses)
        should allow_value(["1.2.3.4/24 5.6.7.8/24"]).for(:permitted_ip_addresses)
        should allow_value(20.times.map { |n| "1.2.3.#{n}" }).for(:permitted_ip_addresses)

        should_not allow_value(["127.0.0.1"]).for(:permitted_ip_addresses)
        should_not allow_value(["192.168.0.0/24"]).for(:permitted_ip_addresses)
        should_not allow_value(["10.0.0.0/24"]).for(:permitted_ip_addresses)
        should_not allow_value(["1.2.3.0/24", "1.2.3.4"]).for(:permitted_ip_addresses)
        should_not allow_value(["1.2.2.0/23"]).for(:permitted_ip_addresses).with_message("can't include IP address ranges larger than /24 for IPv4 or /48 for IPv6 (1.2.2.0/23)")
        should_not allow_value(["0.0.0.0/0"]).for(:permitted_ip_addresses)
        should_not allow_value(["2600::/47"]).for(:permitted_ip_addresses)
        should_not allow_value(["::/0"]).for(:permitted_ip_addresses)
        should_not allow_value(["1.2.3.4", "5.6.0.0/16"]).for(:permitted_ip_addresses)
        should_not allow_value(["0.0.0.0"]).for(:permitted_ip_addresses)
        should_not allow_value(["::"]).for(:permitted_ip_addresses)
        should_not allow_value(21.times.map { |n| "1.2.3.#{n}" }).for(:permitted_ip_addresses)

        # should_not allow_value(["blah"]).for(:permitted_ip_addresses)
        # should_not allow_value(["1.2.3.4/64"]).for(:permitted_ip_addresses)
      end

      context "of IP addresses for moderators" do
        subject { build(:api_key, user: build(:moderator_user)) }

        should_not allow_value([]).for(:permitted_ip_addresses).with_message("can't be blank")
      end

      context "of name" do
        should normalize_attribute(:name).from(" foo\tbar ").to("foo bar")
        should normalize_attribute(:name).from(" ").to("")
        should normalize_attribute(:name).from(nil).to("")
        should normalize_attribute(:name).from("\t\n\u200B").to("")

        should allow_value("").for(:name)
        should_not allow_value("x" * 101).for(:name)
      end

      should "not allow more than 20 API keys per user" do
        user = create(:user)
        create_list(:api_key, 20, user: user) # rubocop:disable FactoryBot/ExcessiveCreateList
        api_key = build(:api_key, user: user)

        assert_equal(false, api_key.valid?)
        assert_includes(api_key.errors[:base], "You can't have more than 20 API keys.")
      end
    end

    context "read_permissions" do
      should "include GET endpoints that read data" do
        assert_includes(ApiKey.read_permissions, "posts:index")
        assert_includes(ApiKey.read_permissions, "posts:show")
        assert_includes(ApiKey.read_permissions, "users:show")
      end

      should "not include endpoints that write data, form pages, or account pages" do
        assert_not_includes(ApiKey.read_permissions, "posts:create")
        assert_not_includes(ApiKey.read_permissions, "posts:update")
        assert_not_includes(ApiKey.read_permissions, "posts:new")
        assert_not_includes(ApiKey.read_permissions, "posts:edit")
        assert_not_includes(ApiKey.read_permissions, "users:deactivate")
        assert_not_includes(ApiKey.read_permissions, "sessions:logout")
        assert_not_includes(ApiKey.read_permissions, "backup_codes:index")
        assert_not_includes(ApiKey.read_permissions, "api_keys:index")
        assert_not_includes(ApiKey.read_permissions, "emails:show")
        assert_not_includes(ApiKey.read_permissions, "login_sessions:index")
        assert_not_includes(ApiKey.read_permissions, "settings:show")
      end
    end

    context "permissions_list" do
      should "not include actions that require reauthentication" do
        assert_not_includes(ApiKey.permissions_list, "api_keys:index")
        assert_not_includes(ApiKey.permissions_list, "emails:index")
        assert_not_includes(ApiKey.permissions_list, "user_actions:index")
        assert_not_includes(ApiKey.permissions_list, "ip_geolocations:index")
        assert_not_includes(ApiKey.permissions_list, "emails:edit")
        assert_not_includes(ApiKey.permissions_list, "users:deactivate")
        assert_not_includes(ApiKey.permissions_list, "admin/users:update")
      end

      should "include actions that don't require reauthentication" do
        assert_includes(ApiKey.permissions_list, "emails:show")
        assert_includes(ApiKey.permissions_list, "users:show")
        assert_includes(ApiKey.permissions_list, "admin/users:edit")
      end
    end

    context "checksum" do
      should "return the CRC32 of the string as 6 base62 digits, padded with leading 0s" do
        assert_equal("10QRG2", ApiKey.checksum("0000000000000000000000000000000z"))
        assert_equal("2wjyrI", ApiKey.checksum("00000000000000000000000000000000"))
        assert_equal("000000", ApiKey.checksum(""))
      end
    end

    should "only include existing endpoints in the presets" do
      assert_empty(ApiKey.presets.values.flatten - ApiKey.permissions_list)
    end

    context "when creating an API key" do
      setup do
        Danbooru.config.stubs(:api_key_prefix).returns("")
        @user = create(:user)
        @request = ActionDispatch::TestRequest.create("REMOTE_ADDR" => Faker::Internet.public_ip_v4_address, "HTTP_USER_AGENT" => Faker::Internet.user_agent)
        @request.session = { session_id: SecureRandom.hex(16), login_id: create(:login_session).id }
        @api_key = create(:api_key, user: @user, request: @request)
      end

      should "record a user event" do
        assert_equal(true, @user.user_events.api_key_create.exists?)
      end

      should "record a user event when updating the key" do
        @api_key.update!(permitted_ip_addresses: ["1.2.3.4"])

        assert_equal(true, @user.user_events.api_key_update.exists?)
      end

      should "record a user event when destroying the key" do
        @api_key.destroy!

        assert_equal(true, @user.user_events.api_key_delete.exists?)
      end

      should "send a dmail to the user" do
        dmail = @user.dmails.first

        assert_equal(1, @user.dmails.count)
        assert_equal(User.system, dmail.from)
        assert_equal("New API key created", dmail.title)
        assert_equal(<<~EOS.chomp, dmail.body)
          A new API key was created for your account.

          If this was you, you can safely ignore this message.

          If this wasn't you, someone else may have access to your account. Delete the key from "your API keys":/api_keys, "change your password":/users/#{@user.id}/password/edit, and check "your account history":/users/#{@user.id}/events for other activity.
        EOS
      end

      should "not create the key if sending the dmail raises an error" do
        Dmail.stubs(:create_automated).raises(ActiveRecord::StatementInvalid)

        assert_raises(ActiveRecord::StatementInvalid) { create(:api_key, user: @user, request: @request) }
        assert_equal([@api_key], @user.api_keys.reload)
      end

      should "mask all but the last 4 characters of the key" do
        assert_equal("…#{@api_key.key.last(4)}", @api_key.masked_key)
        assert_equal("…abcd", build(:api_key, key: "0123456789abcd").masked_key)
      end

      should "generate a unique key ending in a checksum of the random part" do
        assert_match(/\A[0-9A-Za-z]{38}\z/, @api_key.key)
        assert_equal(ApiKey.checksum(@api_key.key.first(32)), @api_key.key.last(6))
      end

      should "save the generated key and not change it when the key is loaded again" do
        assert_equal(@api_key.key, ApiKey.find(@api_key.id).key)
        assert_not_equal(@api_key.key, ApiKey.new.key)
      end

      should "validate that the generated key is unique" do
        ApiKey.stubs(:generate_key).returns(@api_key.key)

        assert_equal(true, ApiKey.new.key_changed?)
        assert_equal(false, build(:api_key, user: @user).valid?)
      end

      context "with a key prefix" do
        setup do
          Danbooru.config.stubs(:api_key_prefix).returns("test_")
        end

        should "start new keys with the prefix" do
          api_key = create(:api_key, user: @user)

          assert_match(/\Atest_[0-9A-Za-z]{38}\z/, api_key.key)
          assert_equal(ApiKey.checksum(api_key.key[5, 32]), api_key.key.last(6))
        end

        should "show the prefix in the masked key" do
          api_key = create(:api_key, user: @user)

          assert_equal("test_…#{api_key.key.last(4)}", api_key.masked_key)
          assert_equal("…abcd", build(:api_key, key: "0123456789abcd").masked_key)
        end
      end

      should "encrypt the key in the database" do
        assert_equal(true, @api_key.encrypted_attribute?(:key))
        assert_not_includes(@api_key.ciphertext_for(:key), @api_key.key)
      end

      should "authenticate with an unencrypted key from before keys were encrypted" do
        # Write the key with raw SQL, which skips encryption.
        ApiKey.where(id: @api_key.id).update_all(["key = ?", "unencrypted_key"]) # rubocop:disable Rails/SkipsModelValidations

        assert_equal([@user, @api_key], @user.authenticate_api_key("unencrypted_key"))
      end

      should "still authenticate after an unencrypted key is encrypted" do
        key = @api_key.key
        # Write the key with raw SQL, which skips encryption.
        ApiKey.where(id: @api_key.id).update_all(["key = ?", key]) # rubocop:disable Rails/SkipsModelValidations
        ApiKey.find(@api_key.id).encrypt

        assert_equal(true, ApiKey.find(@api_key.id).encrypted_attribute?(:key))
        assert_equal([@user, @api_key], @user.authenticate_api_key(key))
      end

      should "not authenticate with the encrypted key stored in the database" do
        assert_equal(false, @user.authenticate_api_key(@api_key.ciphertext_for(:key)))
      end

      should "authenticate via api key" do
        assert_equal([@user, @api_key], @user.authenticate_api_key(@api_key.key))
      end

      should "not authenticate with the wrong api key" do
        assert_equal(false, @user.authenticate_api_key("xxx"))
      end

      should "not authenticate with the wrong name" do
        assert_equal(false, create(:user).authenticate_api_key(@api_key.key))
      end
    end
  end
end
