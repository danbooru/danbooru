require "test_helper"

class UserMailerTest < ActionMailer::TestCase
  context "UserMailer" do
    setup do
      @user = create(:user, email_address: build(:email_address))
    end

    context "every email" do
      should "say what kind of email it is" do
        assert_equal("welcome_user", UserMailer.welcome_user(@user)["X-Danbooru-Mailer"].to_s)
        assert_equal("dmca_complaint", UserMailer.with(dmca: { email: "test@example.com" }).dmca_complaint(to: "test@example.com")["X-Danbooru-Mailer"].to_s)
      end

      should "include the headers from the mail_headers config" do
        Danbooru.config.stubs(:mail_headers).returns(%{X-Tag: %{mailer}\n\nX-Json: {"campaign_id": "%{mailer}", "rate": "100%"}\n})
        mail = UserMailer.password_reset(@user)

        assert_equal("password_reset", mail["X-Tag"].to_s)
        assert_equal('{"campaign_id": "password_reset", "rate": "100%"}', mail["X-Json"].to_s)
      end

      should "replace existing headers instead of adding them twice" do
        Danbooru.config.stubs(:mail_headers).returns("X-Danbooru-Mailer: other\r\n")
        mail = UserMailer.password_reset(@user)

        assert_equal(["other"], mail.header.fields.select { |field| field.name == "X-Danbooru-Mailer" }.map(&:value))
      end

      should "skip malformed lines in the mail_headers config" do
        Danbooru.config.stubs(:mail_headers).returns("no colon\n: no name\nX Space: bad\nX-Tag: ok")
        mail = UserMailer.password_reset(@user)

        assert_equal(["X-Tag"], mail.header.fields.map(&:name).grep(/\A(X-Tag|no colon|X Space|)\z/))
      end
    end

    context "links in emails" do
      should "be full URLs on the site's canonical domain" do
        mail = UserMailer.welcome_user(@user)
        links = Nokogiri::HTML5(mail.body.to_s).css("a").pluck("href")

        assert_includes(links, "#{Danbooru.config.canonical_url}/")
        assert_empty(links.reject { |link| link.start_with?("#{Danbooru.config.canonical_url}/") })
        assert_equal("#{@user.name} <#{Danbooru.config.canonical_url}/users/#{@user.id}>", mail["X-Danbooru-User"].to_s)
        assert(mail["List-Unsubscribe"].to_s.start_with?("<#{Danbooru.config.canonical_url}/"))
      end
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

    context "dmail_complaint method" do
      should "work" do
        dmca = {
          name: "John Doe",
          email: "test@example.com",
          address: "123 Fake Street",
          infringing_urls: "https://example.com/1.html\nhttps://example.com/2.html",
          original_urls: "https://google.com/1.html\nhttps://google.com/2.html",
          proof: "source: me",
          signature: "John Doe",
        }

        mail = UserMailer.with(dmca: dmca).dmca_complaint(to: dmca[:email])
        assert_emails(1) { mail.deliver_now }
      end

      should "not allow line breaks in the address to add headers" do
        dmca = { name: "John Doe", email: "test@example.com\r\nBcc: victim@example.com" }
        mail = UserMailer.with(dmca: dmca).dmca_complaint(to: dmca[:email])

        headers = mail.encoded.split("\r\n\r\n", 2).first
        assert_no_match(/^Bcc:/i, headers)
        assert_nil(mail.bcc)
      end
    end
  end
end
