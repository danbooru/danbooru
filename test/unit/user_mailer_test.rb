require "test_helper"

class UserMailerTest < ActionMailer::TestCase
  context "UserMailer" do
    setup do
      @user = create(:user, email_address: build(:email_address))
    end

    context "dmail_notice method" do
      should "work" do
        @dmail = create(:dmail, owner: @user, to: @user)
        mail = UserMailer.dmail_notice(@dmail)
        assert_not_nil(mail.header["List-Unsubscribe"])
        assert_emails(1) { mail.deliver_now }
      end

      should "work when the dmail contains wiki links" do
        create(:tag, name: "touhou")
        create(:tag, name: "bkub", category: Tag.categories.artist)

        dmail = create(:dmail, owner: @user, to: @user, body: "[[touhou]] [[bkub]]")
        mail = UserMailer.dmail_notice(dmail)

        assert_emails(1) { mail.deliver_now }
      end

      should "not send an email for a user without an email address" do
        @user = create(:user)
        @dmail = create(:dmail, owner: @user, to: @user)
        mail = UserMailer.dmail_notice(@dmail)
        assert_emails(0) { mail.deliver_now }
      end

      should "not send an email for a user with an undeliverable address" do
        @user = create(:user, email_address: build(:email_address, is_deliverable: false))
        @dmail = create(:dmail, owner: @user, to: @user)
        mail = UserMailer.dmail_notice(@dmail)
        assert_emails(0) { mail.deliver_now }
      end

      should "not send an email for a user with an unverified address" do
        @user = create(:user, email_address: build(:email_address, is_verified: false))
        @dmail = create(:dmail, owner: @user, to: @user)
        mail = UserMailer.dmail_notice(@dmail)
        assert_emails(0) { mail.deliver_now }
      end
    end

    context "password_reset method" do
      should "work" do
        mail = UserMailer.password_reset(@user)
        assert_emails(1) { mail.deliver_now }
      end
    end

    context "email_change_confirmation method" do
      should "work" do
        mail = UserMailer.email_change_confirmation(@user)
        assert_emails(1) { mail.deliver_now }
      end

      should "not fail for a user without an email address" do
        @user = create(:user)
        mail = UserMailer.email_change_confirmation(@user)
        assert_emails(0) { mail.deliver_now }
      end
    end

    context "login_verification method" do
      should "work" do
        @user_event = create(:user_event, user: @user, category: :login_pending_verification)
        mail = UserMailer.login_verification(@user_event)
        assert_emails(1) { mail.deliver_now }
      end
    end

    context "welcome_user method" do
      should "work" do
        mail = UserMailer.welcome_user(@user)
        assert_emails(1) { mail.deliver_now }
      end

      should "not fail for a user without an email address" do
        @user = create(:user)
        mail = UserMailer.welcome_user(@user)
        assert_emails(0) { mail.deliver_now }
      end
    end

    context "send_backup_code method" do
      should "work" do
        @user.generate_backup_codes!
        mail = UserMailer.send_backup_code(@user)

        assert_emails(1) { mail.deliver_now }
      end
    end

    context "dmca_complaint method" do
      should "send the whole request to the DMCA address with a link to it" do
        Danbooru.config.stubs(:dmca_email).returns("dmca@danbooru.example.com")
        dmca = create(:dmca_request, address: "123 Fake Street\nApt 4", infringing_urls: "Please remove https://example.com/1.html\nhttps://example.com/2.html")

        mail = UserMailer.with(dmca: dmca, request_id: "req-123").dmca_complaint
        assert_equal(["dmca@danbooru.example.com"], mail.to)
        assert_equal("DMCA request ##{dmca.id}", mail.subject)
        assert_equal("req-123", mail.header["X-Request-Id"].to_s)
        assert_includes(mail.body.decoded, Routes.dmca_request_url(dmca))
        assert_includes(mail.body.decoded, "123 Fake Street\nApt 4")
        assert_includes(mail.body.decoded, "Please remove https://example.com/1.html\nhttps://example.com/2.html")
        assert_emails(1) { mail.deliver_now }
      end
    end

    context "dmca_confirmation method" do
      should "send a confirmation without the request's contents to the submitter" do
        Danbooru::EmailAddress.any_instance.stubs(:undeliverable?).returns(false)
        dmca = create(:dmca_request, name: "John Doe", email: "test@gmail.com", address: "123 Fake Street", proof: "source: me", signature: "John Sig")

        mail = UserMailer.with(dmca: dmca, request_id: "req-123").dmca_confirmation
        assert_equal(["test@gmail.com"], mail.to)
        assert_equal("req-123", mail.header["X-Request-Id"].to_s)
        assert_no_match(%r{John Doe|John Sig|123 Fake Street|source: me|example\.com/1\.html|google\.com/1\.html|#{dmca.id}}, mail.body.decoded)
        assert_emails(1) { mail.deliver_now }
      end

      should "not send the confirmation to undeliverable addresses" do
        Danbooru::EmailAddress.any_instance.stubs(:undeliverable?).returns(true)
        mail = UserMailer.with(dmca: create(:dmca_request)).dmca_confirmation

        assert_emails(0) { mail.deliver_now }
      end

      should "not allow line breaks in the address to add headers" do
        dmca = DmcaRequest.new(email: "test@example.com\r\nBcc: victim@example.com")
        mail = UserMailer.with(dmca: dmca).dmca_confirmation

        headers = mail.encoded.split("\r\n\r\n", 2).first
        assert_no_match(/^Bcc:/i, headers)
        assert_nil(mail.bcc)
        assert_emails(0) { mail.deliver_now }
      end
    end
  end
end
