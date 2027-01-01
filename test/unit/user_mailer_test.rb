require "test_helper"

class UserMailerTest < ActionMailer::TestCase
  context "UserMailer" do
    setup do
      @user = create(:user, email_address: build(:email_address))
    end

    context "every email" do
      should "say what kind of email it is" do
        assert_equal("welcome_user", UserMailer.welcome_user(@user)["X-Danbooru-Mailer"].to_s)
        assert_equal("dmca_complaint", UserMailer.with(dmca: create(:dmca_request)).dmca_complaint["X-Danbooru-Mailer"].to_s)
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
      should "send the message to the recipient, with an unsubscribe link" do
        @dmail = create(:dmail, owner: @user, to: @user, title: "Hello", body: "How are you?")
        mail = UserMailer.dmail_notice(@dmail)

        assert_equal([@user.email_address.address], mail.to)
        assert_equal("#{Danbooru.config.canonical_app_name}: #{@dmail.from.name} sent you a message", mail.subject)
        assert_includes(mail.body.to_s, "Hello")
        assert_includes(mail.body.to_s, "How are you?")
        assert_includes(mail.body.to_s, Routes.dmail_url(@dmail))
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

      should "link to the site's own pages with full URLs" do
        dmail = create(:dmail, owner: @user, to: @user, body: 'post #1 "posts":/posts [url]/posts[/url]')
        html = UserMailer.dmail_notice(dmail).body.to_s.parse_html

        assert_equal([Routes.post_url(1), Routes.posts_url, Routes.posts_url], html.css(".prose a").pluck("href"))
      end

      should "use the canonical domain for links to an alternate domain" do
        Danbooru.config.stubs(:alternate_domains).returns(["betabooru.example.com"])
        dmail = create(:dmail, owner: @user, to: @user, body: "https://betabooru.example.com/posts/1 https://betabooru.example.com/wiki_pages/touhou")
        links = UserMailer.dmail_notice(dmail).body.to_s.parse_html.css(".prose a")

        assert_equal([Routes.post_url(1), Routes.wiki_page_url("touhou")], links.pluck("href"))
        assert_equal(["post #1", "touhou"], links.map(&:text))
      end

      should "use full URLs for artist links and links inside tag request embeds" do
        create(:tag, name: "bkub", category: Tag.categories.artist)
        tag_alias = create(:tag_alias, antecedent_name: "foo", consequent_name: "bar")
        dmail = create(:dmail, owner: @user, to: @user, body: "[[bkub]]\n\n[ta:#{tag_alias.id}]\n\n[ta:#{tag_alias.id}]")
        html = UserMailer.dmail_notice(dmail).body.to_s.parse_html

        alias_url = Routes.tag_alias_url(tag_alias)
        expected_urls = [Routes.show_or_new_artists_url(name: "bkub"), alias_url, Routes.wiki_page_url("foo"), Routes.wiki_page_url("bar"), alias_url]
        assert_equal(expected_urls, html.css(".prose a").pluck("href"))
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

      should "show HTML in the title as text" do
        user = create(:user, email_address: build(:email_address))
        dmail = create(:dmail, owner: user, to: user, title: "a <b> & c", body: "hello")
        html = UserMailer.dmail_notice(dmail).body.to_s

        assert_includes(html, "a &lt;b&gt; &amp; c")
        assert_equal("a <b> & c", html.parse_html.at_css(".prose > b").text)
      end
    end

    context "password_reset method" do
      should "send a link that resets the user's password" do
        mail = UserMailer.password_reset(@user)
        link = mail.body.to_s.parse_html.css("a").find { |a| a.text == "Reset password" }["href"]

        assert_equal([@user.email_address.address], mail.to)
        assert_equal(@user, User.find_by_token_for(:password_reset, Danbooru::URL.parse(link).params["user[signed_id]"]))
        assert_emails(1) { mail.deliver_now }
      end
    end

    context "email_change_confirmation method" do
      should "send a verification link to the new address" do
        @user.email_address.update!(address: "new@gmail.com")
        mail = UserMailer.email_change_confirmation(@user)
        link = mail.body.to_s.parse_html.css("a").find { |a| a.text == "Verify email address" }["href"]

        assert_equal(["new@gmail.com"], mail.to)
        assert_equal(@user.email_address, EmailAddress.find_by_token_for(:verification, Danbooru::URL.parse(link).params["email_verification_key"]))
        assert_emails(1) { mail.deliver_now }
      end

      should "not fail for a user without an email address" do
        @user = create(:user)
        mail = UserMailer.email_change_confirmation(@user)
        assert_emails(0) { mail.deliver_now }
      end
    end

    context "password_change_notice method" do
      should "tell the user their password changed, with a link to reset it" do
        mail = UserMailer.password_change_notice(@user)

        assert_equal([@user.email_address.address], mail.to)
        assert_includes(mail.body.to_s.parse_html.css("a").pluck("href"), Routes.password_reset_url)
        assert_includes(mail.body.to_s, Danbooru.config.contact_email)
        assert_emails(1) { mail.deliver_now }
      end

      should "not fail for a user without an email address" do
        mail = UserMailer.password_change_notice(create(:user))
        assert_emails(0) { mail.deliver_now }
      end
    end

    context "account_change_notice method" do
      should "say what changed, and link to the change password page and the account history" do
        mail = UserMailer.account_change_notice(@user, "totp_disable")
        links = mail.body.to_s.parse_html.css("a").pluck("href")

        assert_equal([@user.email_address.address], mail.to)
        assert_equal("Two-factor authentication was disabled on your #{Danbooru.config.app_name} account", mail.subject)
        assert_includes(mail.body.to_s, "Two-factor authentication was disabled")
        assert_includes(links, Routes.edit_password_url)
        assert_includes(links, Routes.user_user_events_url(@user))
        assert_emails(1) { mail.deliver_now }
      end

      should "not fail for a user without an email address" do
        mail = UserMailer.account_change_notice(create(:user), "api_key_create")
        assert_emails(0) { mail.deliver_now }
      end
    end

    context "email_change_notice method" do
      should "tell the old address about the change without revealing the new address" do
        @user.email_address.update!(address: "new@gmail.com")
        mail = UserMailer.email_change_notice(@user, UserMailer.encrypt_address("old@gmail.com"))
        links = mail.body.to_s.parse_html.css("a").pluck("href")

        assert_equal(["old@gmail.com"], mail.to)
        assert_includes(mail.body.to_s, @user.name)
        assert_includes(links, Routes.edit_password_url)
        assert_includes(links, Routes.edit_user_email_url(@user))
        assert_includes(mail.body.to_s, Danbooru.config.contact_email)
        assert_not_includes(mail.encoded, "new@gmail.com")
        assert_emails(1) { mail.deliver_now }
      end
    end

    context "login_verification method" do
      should "send a link that verifies the login" do
        @user_event = create(:user_event, user: @user, category: :login_pending_verification)
        mail = UserMailer.login_verification(@user_event)
        assert_emails(1) { mail.deliver_now }
        assert_match("/login_verification/new?signed_login_event=", mail.body.to_s)
        assert_match(%r{href="http://[^"]*/password_reset"}, mail.body.to_s)
      end

      should "say the login is from a new location unless the user has to verify every login" do
        Danbooru.config.stubs(:require_2fa_for_approvers?).returns(true)
        Danbooru.config.stubs(:mail_delivery_url).returns("smtp://localhost")

        mail = UserMailer.login_verification(create(:user_event, user: create(:builder_user), category: :login_pending_verification))
        assert_equal("Verify login from new location", mail.subject)
        assert_match(/from a new location/, mail.body.to_s)

        mail = UserMailer.login_verification(create(:user_event, user: create(:approver_user), category: :login_pending_verification))
        assert_equal("Verify your login", mail.subject)
        assert_no_match(/new location/, mail.body.to_s)
      end
    end

    context "welcome_user method" do
      should "send a verification link to the user" do
        mail = UserMailer.welcome_user(@user)
        link = mail.body.to_s.parse_html.css("a").find { |a| a.text == "Verify email address" }["href"]

        assert_equal([@user.email_address.address], mail.to)
        assert_equal(@user.email_address, EmailAddress.find_by_token_for(:verification, Danbooru::URL.parse(link).params["email_verification_key"]))
        assert_emails(1) { mail.deliver_now }
      end

      should "not fail for a user without an email address" do
        @user = create(:user)
        mail = UserMailer.welcome_user(@user)
        assert_emails(0) { mail.deliver_now }
      end
    end

    context "send_backup_code method" do
      should "send the user one backup code, with any leading zeros" do
        @user.update!(backup_codes: [123, 45_678_901])
        mail = UserMailer.send_backup_code(@user)

        assert_equal([@user.email_address.address], mail.to)
        assert_includes(mail.body.to_s, "00000123")
        assert_not_includes(mail.body.to_s, "45678901")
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
        dmca = create(:dmca_request, submitter_name: "John Doe", submitter_email: "test@gmail.com", address: "123 Fake Street", proof: "source: me", signature: "John Sig")

        mail = UserMailer.with(dmca: dmca, request_id: "req-123").dmca_confirmation
        assert_equal(["test@gmail.com"], mail.to)
        assert_equal("req-123", mail.header["X-Request-Id"].to_s)
        assert_no_match(%r{John Doe|John Sig|123 Fake Street|source: me|example\.com/1\.html|google\.com/1\.html}, mail.body.decoded)
        assert_not_includes(mail.body.decoded, Routes.dmca_request_url(dmca))
        assert_emails(1) { mail.deliver_now }
      end

      should "not send the confirmation to undeliverable addresses" do
        Danbooru::EmailAddress.any_instance.stubs(:undeliverable?).returns(true)
        mail = UserMailer.with(dmca: create(:dmca_request)).dmca_confirmation

        assert_emails(0) { mail.deliver_now }
      end

      should "not allow line breaks in the address to add headers" do
        dmca = DmcaRequest.new(submitter_email: "test@example.com\r\nBcc: victim@example.com")
        mail = UserMailer.with(dmca: dmca).dmca_confirmation

        headers = mail.encoded.split("\r\n\r\n", 2).first
        assert_no_match(/^Bcc:/i, headers)
        assert_nil(mail.bcc)
        assert_emails(0) { mail.deliver_now }
      end
    end
  end
end
