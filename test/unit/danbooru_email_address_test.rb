require "test_helper"

class DanbooruEmailAddressTest < ActiveSupport::TestCase
  def assert_undeliverable(expected, address)
    assert_equal(expected, Danbooru::EmailAddress.new(address).undeliverable?)
  end

  context "Danbooru::EmailAddress" do
    context ".is_valid?" do
      should "accept a single email address" do
        assert_equal(true, Danbooru::EmailAddress.is_valid?("foo.bar+baz@gmail.com"))
      end

      should "reject anything that isn't exactly one email address" do
        ["foo@gmail.com\nBcc: bar@gmail.com", "foo@gmail.com\r\nBcc: bar@gmail.com", "foo@gmail.com\nbar@gmail.com", "junk\nfoo@gmail.com", "foo@gmail.com\n", " foo@gmail.com", "foo@gmail.com, bar@gmail.com", "", nil].each do |address|
          assert_equal(false, Danbooru::EmailAddress.is_valid?(address), "expected #{address.inspect} to be invalid")
          assert_nil(Danbooru::EmailAddress.parse(address))
        end
      end

      should "reject email addresses longer than 254 characters" do
        assert_equal(true, Danbooru::EmailAddress.is_valid?("#{"a" * 242}@example.com"))

        too_long = "#{"a" * 243}@example.com"
        assert_equal(false, Danbooru::EmailAddress.is_valid?(too_long))
        assert_nil(Danbooru::EmailAddress.parse(too_long))
        assert_nil(Danbooru::EmailAddress.canonicalize(too_long))
        assert_nil(Danbooru::EmailAddress.correct(too_long))
      end
    end

    context "#canonicalized_address" do
      should "remove the subaddress and periods" do
        assert_equal("foobar@gmail.com", Danbooru::EmailAddress.new("Foo.Bar+spam@googlemail.com").canonicalized_address.to_s)
        assert_equal("foo@yahoo.com", Danbooru::EmailAddress.new("foo-spam@yahoo.com").canonicalized_address.to_s)
      end

      should "only remove repeated or leading periods for sites that ignore periods" do
        assert_equal("foobar@gmail.com", Danbooru::EmailAddress.new("foo..bar@gmail.com").canonicalized_address.to_s)
        assert_equal("foo@gmail.com", Danbooru::EmailAddress.new(".foo@gmail.com").canonicalized_address.to_s)
        assert_equal("foo..bar@example.com", Danbooru::EmailAddress.new("foo..bar@example.com").canonicalized_address.to_s)
      end

      should "remove periods left at the end of the name by removing the subaddress" do
        assert_equal("foo@outlook.com", Danbooru::EmailAddress.new("foo.+bar@hotmail.com").canonicalized_address.to_s)
        assert_equal("foo@yahoo.com", Danbooru::EmailAddress.new("foo..-bar@yahoo.com").canonicalized_address.to_s)
      end

      should "keep the whole name when removing the subaddress and periods would leave nothing" do
        assert_equal("+x@gmail.com", Danbooru::EmailAddress.new("+x@gmail.com").canonicalized_address.to_s)
        assert_equal("+@gmail.com", Danbooru::EmailAddress.new("+@gmail.com").canonicalized_address.to_s)
        assert_equal(".+a@gmail.com", Danbooru::EmailAddress.new(".+a@gmail.com").canonicalized_address.to_s)
        assert_equal("-x@yahoo.com", Danbooru::EmailAddress.new("-x@yahoo.com").canonicalized_address.to_s)
      end
    end

    context ".correct" do
      should "fix mistakes from copying and pasting addresses" do
        assert_equal("foo@example.com", Danbooru::EmailAddress.correct("Foo Bar <foo@example.com>").to_s)
        assert_equal("foo@gmail.com", Danbooru::EmailAddress.correct("https://www.foo@gmail.com").to_s)
        assert_equal("foo@web.de", Danbooru::EmailAddress.correct("foo@web.de/").to_s)
        assert_equal("Foo@gmail.com", Danbooru::EmailAddress.correct("Foo@Gmail.com").to_s)
      end

      should "fix misspelled domains" do
        assert_equal("foo@gmail.com", Danbooru::EmailAddress.correct("foo@gamil.com").to_s)
        assert_equal("foo@gmail.com", Danbooru::EmailAddress.correct("foo@gmail.con").to_s)
        assert_equal("foo@hotmail.com", Danbooru::EmailAddress.correct("foo@hotmai.com").to_s)
        assert_equal("foo@yahoo.com", Danbooru::EmailAddress.correct("foo@yahoo").to_s)
      end

      should "not change valid addresses" do
        assert_equal("foo+bar@example.co.jp", Danbooru::EmailAddress.correct("foo+bar@example.co.jp").to_s)
        assert_equal("foo@mail.com", Danbooru::EmailAddress.correct("foo@mail.com").to_s)
      end

      should "return nil for addresses that can't be fixed" do
        assert_nil(Danbooru::EmailAddress.correct("foo"))
        assert_nil(Danbooru::EmailAddress.correct(nil))
      end
    end

    context "#corrected_address" do
      should "return the address with typos fixed" do
        assert_equal("foo@gmail.com", Danbooru::EmailAddress.new("foo@gamil.com").corrected_address.to_s)
      end
    end

    context "#subaddress" do
      should "return the part of the name after the separator used by the site" do
        assert_equal("spam", Danbooru::EmailAddress.new("foo+spam@gmail.com").subaddress)
        assert_equal("spam", Danbooru::EmailAddress.new("foo-spam@yahoo.com").subaddress)
        assert_nil(Danbooru::EmailAddress.new("foo-spam@gmail.com").subaddress)
        assert_nil(Danbooru::EmailAddress.new("foo+spam@example.com").subaddress)
      end
    end

    context "#is_nondisposable?" do
      should "only return true for well-known email providers" do
        assert_equal(true, Danbooru::EmailAddress.new("foo@gmail.com").is_nondisposable?)
        assert_equal(false, Danbooru::EmailAddress.new("foo@example.com").is_nondisposable?)
      end
    end

    context "equality" do
      should "compare the addresses" do
        address = Danbooru::EmailAddress.new("foo@gmail.com")

        assert_equal(address, Danbooru::EmailAddress.new("foo@gmail.com"))
        assert_not_equal(address, Danbooru::EmailAddress.new("bar@gmail.com"))
        assert_not_equal(address, "foo@gmail.com")
        assert_equal([address], [address, Danbooru::EmailAddress.new("foo@gmail.com")].uniq)
      end
    end

    context "#to_json" do
      should "accept options" do
        assert_equal('{"email":"foo@example.com"}', { email: Danbooru::EmailAddress.new("foo@example.com") }.to_json(only: [:email]))
      end
    end

    context "#undeliverable?" do
      should "return good addresses as deliverable" do
        assert_undeliverable(false, "webmaster@danbooru.donmai.us")
        assert_undeliverable(false, "noizave+spam@gmail.com")
      end

      should "return nonexistent domains as undeliverable" do
        assert_undeliverable(true, "nobody@does.not.exist.donmai.us")
      end

      context "when the MX record points to a local IP" do
        setup do
          Danbooru::EmailAddress.any_instance.stubs(:smtp_enabled?).returns(true)
          Danbooru::EmailAddress.any_instance.stubs(:mx_domain).returns("smtp.attacker.example")
        end

        %w[127.0.0.1 169.254.169.254 10.0.0.1 192.168.1.1 0.0.0.0 192.0.0.192 ::1 ::ffff:169.254.169.254 ::7f00:1 2002:a9fe:a9fe::1 64:ff9b::a9fe:a9fe 2001:0:4136:e378:8000:63bf:3fff:fdd2].each do |ip|
          should "not connect to #{ip}" do
            resolved_ip = ip.include?(":") ? Resolv::IPv6.create(ip) : Resolv::IPv4.create(ip)
            Resolv::DNS.any_instance.stubs(:getaddress).with("smtp.attacker.example").returns(resolved_ip)
            Net::SMTP.expects(:new).never

            assert_equal(true, Danbooru::EmailAddress.new("foo@attacker.example").undeliverable?)
          end
        end
      end

      should "connect to the resolved IP of a public MX server" do
        Danbooru::EmailAddress.any_instance.stubs(:smtp_enabled?).returns(true)
        Danbooru::EmailAddress.any_instance.stubs(:mx_domain).returns("smtp.example.com")
        Resolv::DNS.any_instance.stubs(:getaddress).with("smtp.example.com").returns(Resolv::IPv4.create("93.184.215.14"))
        Net::SMTP.expects(:new).with("93.184.215.14", tls_hostname: "smtp.example.com").raises(Net::OpenTimeout)

        assert_equal(false, Danbooru::EmailAddress.new("foo@example.com").undeliverable?)
      end

      # XXX these tests are known to fail if your network blocks port 25.
      should_eventually "return nonexistent addresses as undeliverable" do
        assert_undeliverable(true, "does.not.exist.13yoigo34iy@gmail.com")
        assert_undeliverable(true, "does.not.exist.13yoigo34iy@outlook.com")
        assert_undeliverable(true, "does.not.exist.13yoigo34iy@hotmail.com")
      end
    end
  end
end
