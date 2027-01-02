require "test_helper"

class DmcaRequestsControllerTest < ActionDispatch::IntegrationTest
  context "new action" do
    should "work for anonymous users" do
      get dmca_path
      assert_response :success
      assert_select "input[type='checkbox'][name='dmca_request[perjury_agree]'][required]:not([checked])"
      assert_select "input[type='checkbox'][name='dmca_request[good_faith_agree]'][required]:not([checked])"
    end

    should "prefill the form from the URL" do
      get dmca_path, params: { dmca_request: { submitter_name: "Jane Doe", infringing_urls: "https://danbooru.donmai.us/posts/1" }}

      assert_response :success
      assert_select "input[name='dmca_request[submitter_name]'][value='Jane Doe']"
      assert_select "textarea[name='dmca_request[infringing_urls]']", text: "https://danbooru.donmai.us/posts/1"
    end

    should "not prefill the signature or the agreements from the URL" do
      get dmca_path, params: { dmca_request: { signature: "Jane Doe" }}
      assert_response 403

      get dmca_path, params: { dmca_request: { perjury_agree: "1", good_faith_agree: "1" }}
      assert_response 403
    end

    should "return 400 for a malformed dmca_request param" do
      get dmca_path, params: { dmca_request: "not a hash" }
      assert_response 400
    end
  end

  context "template action" do
    should "work for anonymous users" do
      get template_dmca_path
      assert_response :success
    end
  end

  context "create action" do
    setup do
      @valid_dmca = {
        submitter_name: "John Doe",
        submitter_email: "test@gmail.com",
        address: "123 Fake Street",
        infringing_urls: "https://example.com/1.html\nhttps://example.com/2.html",
        original_urls: "https://google.com/1.html\nhttps://google.com/2.html",
        proof: "source: me",
        signature: "John Doe",
      }
      @agreements = { perjury_agree: "1", good_faith_agree: "1" }
      Danbooru.config.stubs(:dmca_email).returns("dmca@danbooru.example.com")
      Danbooru::EmailAddress.any_instance.stubs(:undeliverable?).returns(false)
    end

    should "create a pending DMCA request and email it to the DMCA address and a confirmation to the submitter in the background" do
      post dmca_path, params: { dmca_request: { **@valid_dmca, **@agreements }}

      assert_response :success
      assert_equal("no-store", response.headers["Cache-Control"])
      dmca_request = DmcaRequest.last
      assert_equal("pending", dmca_request.status)
      assert_equal({ **@valid_dmca, submitter_email: Danbooru::EmailAddress.new(@valid_dmca[:submitter_email]) }, dmca_request.attributes.symbolize_keys.slice(*@valid_dmca.keys))

      assert_emails 0
      assert_no_match(/test@gmail\.com/, enqueued_jobs.pluck(:args).to_json)
      perform_enqueued_jobs

      complaint = ActionMailer::Base.deliveries.find { |mail| mail.to == ["dmca@danbooru.example.com"] }
      confirmation = ActionMailer::Base.deliveries.find { |mail| mail.to == ["test@gmail.com"] }
      assert_equal(2, ActionMailer::Base.deliveries.size)
      assert_includes(complaint.body.decoded, Routes.dmca_request_url(dmca_request))
      assert_includes(complaint.body.decoded, "123 Fake Street")
      assert_no_match(%r{John Doe|123 Fake Street|example\.com/1\.html|google\.com/1\.html}, confirmation.body.decoded)
      assert_not_includes(confirmation.body.decoded, Routes.dmca_request_url(dmca_request))
    end

    should "not send an email to fake addresses" do
      Danbooru::EmailAddress.any_instance.stubs(:undeliverable?).returns(true)
      post dmca_path, params: { dmca_request: { **@valid_dmca, submitter_email: "fake@example.com", **@agreements }}

      assert_response :success
      assert_equal("fake@example.com", DmcaRequest.last.submitter_email.to_s)

      perform_enqueued_jobs
      assert_equal([["dmca@danbooru.example.com"]], ActionMailer::Base.deliveries.map(&:to))
    end

    should "show the form again with the submitted values when rate limited" do
      Danbooru.config.stubs(:rate_limits_enabled?).returns(true)

      3.times do
        post dmca_path, params: { dmca_request: { **@valid_dmca, **@agreements }}
        assert_response :success
      end

      post dmca_path, params: { dmca_request: { **@valid_dmca, submitter_name: "Jane Doe", **@agreements }}
      assert_response 429
      assert_equal(3, DmcaRequest.count)
      assert_select "#notice", text: /too many DMCA notices/
      assert_select "input[name='dmca_request[submitter_name]'][value='Jane Doe']"
      assert_select "textarea[name='dmca_request[infringing_urls]']", text: /2\.html/
    end

    should "allow 3 DMCA notices every 5 minutes" do
      Danbooru.config.stubs(:rate_limits_enabled?).returns(true)
      freeze_time

      3.times do
        post dmca_path, params: { dmca_request: { **@valid_dmca, **@agreements }}
        assert_response :success
      end

      post dmca_path, params: { dmca_request: { **@valid_dmca, **@agreements }}
      assert_response 429
      assert_select "#notice", text: /Wait a few minutes/

      travel 5.minutes
      post dmca_path, params: { dmca_request: { **@valid_dmca, **@agreements }}
      assert_response :success
    end

    should "not consume rate limit tokens on validation errors" do
      Danbooru.config.stubs(:rate_limits_enabled?).returns(true)

      4.times do
        post dmca_path, params: { dmca_request: { **@valid_dmca, submitter_email: "not an email", **@agreements }}
        assert_response 422
      end

      post dmca_path, params: { dmca_request: { **@valid_dmca, **@agreements }}
      assert_response :success
    end

    should "rate limit invalid DMCA requests separately" do
      Danbooru.config.stubs(:rate_limits_enabled?).returns(true)
      freeze_time

      5.times do
        post dmca_path, params: { dmca_request: { **@valid_dmca, submitter_email: "not an email", **@agreements }}
        assert_response 422
      end

      post dmca_path, params: { dmca_request: { **@valid_dmca, submitter_email: "not an email", **@agreements }}
      assert_response 429
      assert_select "#notice", text: /submitting too fast. Wait a few seconds/
      assert_select "input[name='dmca_request[submitter_email]'][value='not an email']"

      post dmca_path, params: { dmca_request: { **@valid_dmca, **@agreements }}
      assert_response :success
    end

    should "rate limit confirmation emails per recipient address across IPs and email aliases" do
      Danbooru.config.stubs(:rate_limits_enabled?).returns(true)

      emails = %w[test@gmail.com t.e.s.t@gmail.com test+1@gmail.com test@googlemail.com]
      emails.each_with_index do |email, i|
        reset!
        post dmca_path, params: { dmca_request: { **@valid_dmca, submitter_email: email, **@agreements }}, headers: { "REMOTE_ADDR" => "1.2.#{i + 1}.1" }
        assert_response :success
      end

      perform_enqueued_jobs
      recipients = ActionMailer::Base.deliveries.map(&:to)
      assert_equal(4, recipients.count(["dmca@danbooru.example.com"]))
      assert_equal(3, recipients.count { |to| to != ["dmca@danbooru.example.com"] })
    end

    should "accept a solved captcha, which can only be verified once" do
      Danbooru.config.stubs(:captcha_site_key).returns("site-key")
      Danbooru.config.stubs(:captcha_secret_key).returns("secret-key")
      CaptchaService.any_instance.stubs(:request).returns(
        { "success" => true, "hostname" => "www.example.com" },
        { "success" => false, "error-codes" => ["timeout-or-duplicate"] },
      )

      post dmca_path, params: { "dmca_request" => { **@valid_dmca, **@agreements }, "cf-turnstile-response" => "token" }

      assert_response :success
      assert_equal(1, DmcaRequest.count)
    end

    should "verify the captcha when enabled" do
      Danbooru.config.stubs(:captcha_site_key).returns("site-key")
      Danbooru.config.stubs(:captcha_secret_key).returns("secret-key")
      CaptchaService.any_instance.stubs(:request).returns({ "success" => false, "error-codes" => ["missing-input-response"] })

      get dmca_path
      assert_response :success
      assert_select ".cf-turnstile[data-action='dmca']"

      post dmca_path, params: { dmca_request: { **@valid_dmca, **@agreements }}
      assert_response 422
      assert_equal(0, DmcaRequest.count)
      assert_enqueued_emails 0
      assert_select "#notice", text: /captcha wasn't completed/
      assert_select "input[name='dmca_request[submitter_name]'][value='John Doe']"
      assert_select "textarea[name='dmca_request[infringing_urls]']", text: /2\.html/
      assert_select "textarea[name='dmca_request[proof]']", text: "source: me"
    end

    should "show the form again for a missing complaint" do
      post dmca_path

      assert_response 422
      assert_equal(0, DmcaRequest.count)
    end

    should "return 400 for a malformed complaint" do
      post dmca_path, params: { dmca_request: "not a hash" }
      assert_response 400

      assert_equal(0, DmcaRequest.count)
      assert_enqueued_emails 0
    end

    should "return 403 for non-scalar attributes" do
      post dmca_path, params: { dmca_request: { **@valid_dmca, submitter_name: ["array"], **@agreements }}
      assert_response 403

      assert_equal(0, DmcaRequest.count)
      assert_enqueued_emails 0
    end

    should "reject non-HTML formats" do
      post "/dmca.json", params: { dmca_request: { **@valid_dmca, **@agreements }}

      assert_response 404
      assert_equal(0, DmcaRequest.count)
      assert_enqueued_emails 0

      post "/dmca.xml", params: { dmca_request: { **@valid_dmca, **@agreements }}

      assert_response 404
      assert_equal(0, DmcaRequest.count)
      assert_enqueued_emails 0

      post dmca_path, params: { dmca_request: { **@valid_dmca, **@agreements }}, headers: { "Accept" => "application/json" }

      assert_response 406
      assert_equal(0, DmcaRequest.count)
      assert_enqueued_emails 0

      post dmca_path, params: { dmca_request: { **@valid_dmca, **@agreements }}, headers: { "Accept" => "application/xml" }

      assert_response 406
      assert_equal(0, DmcaRequest.count)
      assert_enqueued_emails 0
    end

    should "not allow setting the status" do
      post dmca_path, params: { dmca_request: { **@valid_dmca, status: "handled", **@agreements }}

      assert_response 403
      assert_equal(0, DmcaRequest.count)
      assert_enqueued_emails 0
    end

    should "show the errors and keep the submitted values when the request is invalid" do
      post dmca_path, params: { dmca_request: { **@valid_dmca, submitter_email: "not an email", perjury_agree: "1" }}

      assert_response 422
      assert_equal(0, DmcaRequest.count)
      assert_enqueued_emails 0

      assert_select "#notice", text: /Email is invalid/
      assert_select "input[name='dmca_request[submitter_name]'][value='John Doe']"
      assert_select "input[name='dmca_request[submitter_email]'][value='not an email']"
      assert_select "textarea[name='dmca_request[address]']", text: "123 Fake Street"
      assert_select "textarea[name='dmca_request[infringing_urls]']", text: /2\.html/
      assert_select "textarea[name='dmca_request[proof]']", text: "source: me"
      assert_select "input[type='checkbox'][name='dmca_request[perjury_agree]'][checked]"
      assert_select "input[type='checkbox'][name='dmca_request[good_faith_agree]'][checked]", count: 0

      post dmca_path, params: { dmca_request: { **@valid_dmca, perjury_agree: "false", good_faith_agree: "0" }}
      assert_response 422
      assert_select "input[type='checkbox'][name='dmca_request[perjury_agree]'][checked]", count: 0
      assert_select "input[type='checkbox'][name='dmca_request[good_faith_agree]'][checked]", count: 0
    end

    should "require each agreement, and say which one is missing" do
      assert_no_difference("DmcaRequest.count") { post dmca_path, params: { dmca_request: { **@valid_dmca, perjury_agree: "1" }} }
      assert_response 422
      assert_select "#notice", text: "Good faith statement must be accepted"

      assert_no_difference("DmcaRequest.count") { post dmca_path, params: { dmca_request: { **@valid_dmca, good_faith_agree: "1" }} }
      assert_response 422
      assert_select "#notice", text: "Perjury statement must be accepted"
    end
  end

  context "The DMCA requests controller" do
    setup do
      @superadmin = create(:superadmin_user)
      @admin = create(:admin_user)
      @dmca_request = create(:dmca_request, infringing_urls: "https://example.com/1.html\njavascript:alert(1)")
    end

    context "index action" do
      should "render for the superadmin" do
        get_auth "/admin/dmca_requests", @superadmin, reauthenticate: true

        assert_response :success
        assert_equal("no-store", response.headers["Cache-Control"])
        assert_select "tr#dmca-request-#{@dmca_request.id}"
      end

      should "support searching by status" do
        handled = create(:dmca_request, status: :handled, updater: @superadmin)
        get_auth dmca_requests_path(search: { status: "handled" }), @superadmin, reauthenticate: true

        assert_response :success
        assert_select "tr#dmca-request-#{handled.id}"
        assert_select "tr#dmca-request-#{@dmca_request.id}", count: 0
      end

      should "support searching by exact name and email" do
        other = create(:dmca_request, submitter_name: "Jane Doe", submitter_email: "other@gmail.com")

        get_auth dmca_requests_path(search: { submitter_name: "Jane Doe" }), @superadmin, reauthenticate: true
        assert_response :success
        assert_select "tr#dmca-request-#{other.id}"
        assert_select "tr#dmca-request-#{@dmca_request.id}", count: 0

        get_auth dmca_requests_path(search: { submitter_email: "other@gmail.com" }), @superadmin, reauthenticate: true
        assert_response :success
        assert_select "tr#dmca-request-#{other.id}"
        assert_select "tr#dmca-request-#{@dmca_request.id}", count: 0

        get_auth dmca_requests_path(search: { submitter_name: { x: 1 }}), @superadmin, reauthenticate: true
        assert_response 422
      end

      should "return 422 when searching by an invalid email" do
        @dmca_request.update!(status: :handled, created_at: DmcaRequest::PERSONAL_INFO_RETENTION.ago - 1.day, updater: @superadmin)
        DmcaRequest.prune!

        get_auth dmca_requests_path(search: { submitter_email: "not an email" }, format: :json), @superadmin, reauthenticate: true
        assert_response 422
        assert_equal("submitter_email has an invalid value", response.parsed_body["message"])

        get_auth dmca_requests_path(search: { submitter_email: "someone@example.com" }), @superadmin, reauthenticate: true
        assert_response :success
      end

      should "support searching by Danbooru URLs" do
        url = "#{Danbooru.config.canonical_url}/posts/1234"
        other = create(:dmca_request, infringing_urls: url)

        get_auth dmca_requests_path(search: { danbooru_urls_include_any: "#{url} x" }), @superadmin, reauthenticate: true
        assert_response :success
        assert_select "tr#dmca-request-#{other.id}"
        assert_select "tr#dmca-request-#{@dmca_request.id}", count: 0

        get_auth dmca_requests_path(search: { danbooru_urls_include_all: url }), @superadmin, reauthenticate: true
        assert_response :success
        assert_select "tr#dmca-request-#{other.id}"
        assert_select "tr#dmca-request-#{@dmca_request.id}", count: 0
      end

      should "support searching by infringing URLs" do
        other = create(:dmca_request, infringing_urls: "https://danbooru.donmai.us/posts/1234\nhttps://example.org/foo_bar%20baz")

        get_auth dmca_requests_path(search: { infringing_urls_ilike: "*https://danbooru.donmai.us/posts/1234*" }), @superadmin, reauthenticate: true
        assert_response :success
        assert_select "tr#dmca-request-#{other.id}"
        assert_select "tr#dmca-request-#{@dmca_request.id}", count: 0

        get_auth dmca_requests_path(search: { infringing_urls_ilike: "*POSTS/1234*" }), @superadmin, reauthenticate: true
        assert_response :success
        assert_select "tr#dmca-request-#{other.id}"
        assert_select "tr#dmca-request-#{@dmca_request.id}", count: 0

        get_auth dmca_requests_path(search: { infringing_urls_ilike: "*foo_bar%20*" }), @superadmin, reauthenticate: true
        assert_response :success
        assert_select "tr#dmca-request-#{other.id}"
        assert_select "tr#dmca-request-#{@dmca_request.id}", count: 0

        get_auth dmca_requests_path(search: { infringing_urls_ilike: "*____*" }), @superadmin, reauthenticate: true
        assert_response :success
        assert_select "tr#dmca-request-#{other.id}", count: 0
        assert_select "tr#dmca-request-#{@dmca_request.id}", count: 0

        get_auth dmca_requests_path(search: { infringing_urls_ilike: { x: 1 }}), @superadmin, reauthenticate: true
        assert_response 422
      end

      should "render requests with redacted personal info" do
        @dmca_request.update!(status: :handled, created_at: DmcaRequest::PERSONAL_INFO_RETENTION.ago - 1.day, updater: @superadmin)
        DmcaRequest.prune!
        get_auth dmca_requests_path, @superadmin, reauthenticate: true

        assert_response :success
        assert_select "tr#dmca-request-#{@dmca_request.id}"
      end

      should "render the json for the superadmin" do
        get_auth dmca_requests_path(format: :json), @superadmin, reauthenticate: true

        assert_response :success
        assert_equal([@dmca_request.id], response.parsed_body.pluck("id"))
      end

      should "reject XML format" do
        get_auth dmca_requests_path(format: :xml), @superadmin, reauthenticate: true
        assert_response 406
      end

      should "require the superadmin to reauthenticate" do
        get_auth dmca_requests_path, @superadmin
        assert_redirected_to confirm_password_session_path(url: dmca_requests_path)
      end

      should "not work with an API key" do
        api_key = create(:api_key, user: @superadmin, permitted_ip_addresses: ["1.2.3.4"])
        ActionDispatch::Request.any_instance.stubs(:remote_ip).returns("1.2.3.4")
        get dmca_requests_path(login: @superadmin.name, api_key: api_key.key), as: :json

        assert_redirected_to confirm_password_session_path(url: dmca_requests_path(login: @superadmin.name, api_key: api_key.key))
      end

      should "not render for admins or anonymous users" do
        get dmca_requests_path
        assert_response 403

        get_auth dmca_requests_path, @admin, reauthenticate: true
        assert_response 403
      end

      should "deny anonymous users before validating search or page params" do
        get dmca_requests_path(search: { id: { x: 1 }})
        assert_response 403

        get dmca_requests_path(page: 999_999)
        assert_response 403
      end
    end

    context "show action" do
      should "render for the superadmin" do
        get_auth dmca_request_path(@dmca_request), @superadmin, reauthenticate: true

        assert_response :success
        assert_equal("no-store", response.headers["Cache-Control"])
        assert_select "a[href='https://example.com/1.html']"
        assert_select "a[href^='javascript']", count: 0
      end

      should "link to the posts in the request" do
        post = create(:post)
        Danbooru.config.stubs(:canonical_url).returns("https://booru.example.com")
        dmca_request = create(:dmca_request, infringing_urls: "https://booru.example.com/posts/#{post.id}")
        get_auth dmca_request_path(dmca_request), @superadmin, reauthenticate: true

        assert_response :success
        assert_select "a[href='#{post_path(post)}']"
      end

      should "render for a request with redacted personal info" do
        @dmca_request.update!(status: :handled, created_at: DmcaRequest::PERSONAL_INFO_RETENTION.ago - 1.day, updater: @superadmin)
        DmcaRequest.prune!
        get_auth dmca_request_path(@dmca_request), @superadmin, reauthenticate: true

        assert_response :success
        assert_select "a[href='https://example.com/1.html']"
      end

      should "show the address without extra whitespace, or None if it's blank" do
        dmca_request = create(:dmca_request, address: "1 Street\nCity")
        get_auth dmca_request_path(dmca_request), @superadmin, reauthenticate: true
        assert_response :success
        assert_equal(["1 Street\nCity"], response.parsed_body.css("span.whitespace-pre-wrap").map(&:text))

        dmca_request = create(:dmca_request, address: "")
        get dmca_request_path(dmca_request)
        assert_response :success
        assert_select "tr", text: /\A\s*Address\s*None\s*\z/
      end

      should "linkify URLs inline without splitting prose or allowing XSS" do
        dmca_request = create(
          :dmca_request,
          infringing_urls: "Please remove https://example.com/?a=\"><script>alert(1)</script> and <script>alert(2)</script> javascript:alert(3)",
          proof: "See https://example.com/proof for verification",
        )
        get_auth dmca_request_path(dmca_request), @superadmin, reauthenticate: true

        assert_response :success
        assert_select "a[href='https://example.com/?a=\"><script>alert(1)</script']"
        assert_select "a[href='https://example.com/proof']"
        assert_select "a[href^='javascript']", count: 0
        assert_no_match(/<script>alert\(/, response.body)
      end

      should "render plain text instead of linkifying when there are too many URLs" do
        many_urls = Array.new(DmcaRequest::MAX_LINKIFIED_URLS + 1) { |i| "https://example.com/#{i}" }.join("\n")
        dmca_request = create(:dmca_request, infringing_urls: many_urls, original_urls: many_urls)
        get_auth dmca_request_path(dmca_request), @superadmin, reauthenticate: true

        assert_response :success
        assert_select "a[href='https://example.com/0']", count: 0
        assert_select "p.whitespace-pre-wrap", text: %r{https://example\.com/0}
      end

      should "not render for admins or anonymous users" do
        get dmca_request_path(@dmca_request)
        assert_response 403

        get_auth dmca_request_path(@dmca_request), @admin, reauthenticate: true
        assert_response 403
      end

      should "show a button to ban the request's unbanned posts" do
        post = create(:post)
        banned_post = create(:post, is_banned: true)
        dmca_request = create(:dmca_request, infringing_urls: "#{Routes.post_url(post)}\n#{Routes.post_url(banned_post)}")

        get_auth dmca_request_path(dmca_request), @superadmin, reauthenticate: true
        assert_select "button:not([disabled])", text: "Mark as Handled"
        assert_select "button:not([disabled])", text: "Ban 1 post"

        post.ban!(@superadmin)
        get_auth dmca_request_path(dmca_request), @superadmin, reauthenticate: true
        assert_select "button[disabled]", text: "All posts banned"
      end

      should "not show the ban button when the request is rejected" do
        dmca_request = create(:dmca_request, infringing_urls: Routes.post_url(create(:post)), status: :rejected)
        get_auth dmca_request_path(dmca_request), @superadmin, reauthenticate: true

        assert_response :success
        assert_select "button", text: /Ban/, count: 0
      end

      should "not show the ban button when the request has no posts" do
        get_auth dmca_request_path(@dmca_request), @superadmin, reauthenticate: true

        assert_response :success
        assert_select "button", text: /Ban/, count: 0
      end

      should "render json and reject xml for the superadmin" do
        get_auth dmca_request_path(@dmca_request, format: :json), @superadmin, reauthenticate: true
        assert_response :success
        assert_equal(@dmca_request.id, response.parsed_body["id"])

        get_auth dmca_request_path(@dmca_request, format: :xml), @superadmin, reauthenticate: true
        assert_response 406
      end

      should "return 404 for a nonexistent request" do
        get_auth dmca_request_path(0), @superadmin, reauthenticate: true
        assert_response 404
      end

      should "require the superadmin to reauthenticate" do
        get_auth dmca_request_path(@dmca_request), @superadmin
        assert_redirected_to confirm_password_session_path(url: dmca_request_path(@dmca_request))
      end
    end

    context "ban action" do
      setup do
        @post = create(:post)
        @dmca_request = create(:dmca_request, infringing_urls: Routes.post_url(@post))
      end

      should "ban the request's posts in the background without changing its status" do
        post_auth ban_dmca_request_path(@dmca_request), @superadmin, reauthenticate: true

        assert_redirected_to dmca_request_path(@dmca_request)
        assert_equal("Banning 1 post", flash[:notice])
        assert_equal("pending", @dmca_request.reload.status)
        assert_equal(false, @post.reload.is_banned?)

        perform_enqueued_jobs
        assert_equal(true, @post.reload.is_banned?)
        assert_equal(@superadmin, ModAction.post_ban.last.creator)
      end

      should "only log the ban once" do
        post_auth ban_dmca_request_path(@dmca_request), @superadmin, reauthenticate: true
        post_auth ban_dmca_request_path(@dmca_request), @superadmin, reauthenticate: true
        assert_enqueued_jobs 2, only: BanDmcaRequestPostsJob
        perform_enqueued_jobs

        assert_equal(true, @post.reload.is_banned?)
        assert_equal(1, ModAction.post_ban.where(subject: @post).count)
      end

      should "not ban the posts of a rejected request" do
        @dmca_request.update!(status: :rejected, updater: @superadmin)
        post_auth ban_dmca_request_path(@dmca_request), @superadmin, reauthenticate: true

        assert_redirected_to dmca_request_path(@dmca_request)
        assert_equal("Posts can't be banned from a rejected DMCA request", flash[:notice])
        assert_no_enqueued_jobs(only: BanDmcaRequestPostsJob)
      end

      should "work for json requests" do
        post_auth ban_dmca_request_path(@dmca_request, format: :json), @superadmin, reauthenticate: true
        assert_response :success
        assert_enqueued_jobs(1, only: BanDmcaRequestPostsJob)

        @dmca_request.update!(status: :rejected, updater: @superadmin)
        post_auth ban_dmca_request_path(@dmca_request, format: :json), @superadmin, reauthenticate: true
        assert_response 422
        assert_enqueued_jobs(1, only: BanDmcaRequestPostsJob)
      end

      should "require reauthentication" do
        post_auth ban_dmca_request_path(@dmca_request), @superadmin

        assert_redirected_to confirm_password_session_path(url: ban_dmca_request_path(@dmca_request))
        assert_no_enqueued_jobs(only: BanDmcaRequestPostsJob)
      end

      should "not allow anonymous users, members, or admins to ban the request's posts" do
        post ban_dmca_request_path(@dmca_request)
        assert_response 403

        post_auth ban_dmca_request_path(@dmca_request), create(:user), reauthenticate: true
        assert_response 403

        post_auth ban_dmca_request_path(@dmca_request), @admin, reauthenticate: true
        assert_response 403

        assert_no_enqueued_jobs(only: BanDmcaRequestPostsJob)
      end

      should "reject XML and unknown formats" do
        post_auth ban_dmca_request_path(@dmca_request, format: :xml), @superadmin, reauthenticate: true
        assert_response 406

        post_auth ban_dmca_request_path(@dmca_request, format: :foo), @superadmin, reauthenticate: true
        assert_response 406
      end

      should "return 404 for a request that doesn't exist" do
        post_auth ban_dmca_request_path(0), @superadmin, reauthenticate: true
        assert_response 404
      end
    end

    context "update action" do
      should "allow the superadmin to mark a request as handled" do
        put_auth dmca_request_path(@dmca_request), @superadmin, params: { dmca_request: { status: "handled" }}, reauthenticate: true

        assert_redirected_to dmca_requests_path
        assert_equal("DMCA request ##{@dmca_request.id} marked as handled", flash[:notice])
        assert_equal("handled", @dmca_request.reload.status)
        assert_equal("dmca_request_handled", ModAction.last.category)
        assert_equal(@superadmin, ModAction.last.creator)
        assert_equal(@dmca_request, ModAction.last.subject)
      end

      should "not ban the request's posts" do
        post = create(:post)
        dmca_request = create(:dmca_request, infringing_urls: Routes.post_url(post))

        put_auth dmca_request_path(dmca_request), @superadmin, params: { ban_posts: "true" }, reauthenticate: true

        assert_no_enqueued_jobs(only: BanDmcaRequestPostsJob)
      end

      should "redirect back to the previous page with search params preserved" do
        referer = dmca_requests_path(search: { status: "pending" })
        put_auth dmca_request_path(@dmca_request), @superadmin, params: { dmca_request: { status: "handled" }}, headers: { "HTTP_REFERER" => referer }, reauthenticate: true

        assert_redirected_to referer
      end

      should "reject XML format" do
        put_auth dmca_request_path(@dmca_request, format: :xml), @superadmin, params: { dmca_request: { status: "handled" }}, reauthenticate: true

        assert_response 406
      end

      should "allow the superadmin to reject a request" do
        put_auth dmca_request_path(@dmca_request), @superadmin, params: { dmca_request: { status: "rejected" }}, reauthenticate: true

        assert_redirected_to dmca_requests_path
        assert_equal("rejected", @dmca_request.reload.status)
        assert_equal("dmca_request_rejected", ModAction.last.category)
        assert_equal(@superadmin, ModAction.last.creator)
        assert_equal(@dmca_request, ModAction.last.subject)
      end

      should "allow the superadmin to update a redacted request" do
        @dmca_request.update!(status: :handled, created_at: DmcaRequest::PERSONAL_INFO_RETENTION.ago - 1.day, updater: @superadmin)
        DmcaRequest.prune!

        put_auth dmca_request_path(@dmca_request), @superadmin, params: { dmca_request: { status: "rejected" }}, reauthenticate: true

        assert_redirected_to dmca_requests_path
        assert_equal("rejected", @dmca_request.reload.status)
        assert_equal("dmca_request_rejected", ModAction.last.category)
      end

      should "not allow the superadmin to edit the contents of a request" do
        put_auth dmca_request_path(@dmca_request), @superadmin, params: { dmca_request: { status: "handled", submitter_name: "Jane Doe" }}, reauthenticate: true

        assert_response 403
        assert_equal("John Doe", @dmca_request.reload.submitter_name)
        assert_equal("pending", @dmca_request.status)
      end

      should "not allow a request to be set back to pending" do
        @dmca_request.update!(status: :handled, updater: @superadmin)

        assert_no_difference("ModAction.count") do
          put_auth dmca_request_path(@dmca_request), @superadmin, params: { dmca_request: { status: "pending" }}, reauthenticate: true
        end

        assert_redirected_to dmca_requests_path
        assert_equal("Status can't be set back to pending", flash[:notice])
        assert_equal("handled", @dmca_request.reload.status)
      end

      should "work for json requests" do
        put_auth dmca_request_path(@dmca_request, format: :json), @superadmin, params: { dmca_request: { status: "handled" }}, reauthenticate: true
        assert_response 204
        assert_equal("handled", @dmca_request.reload.status)

        put_auth dmca_request_path(@dmca_request, format: :json), @superadmin, params: { dmca_request: { status: "pending" }}, reauthenticate: true
        assert_response 422
        assert_equal("handled", @dmca_request.reload.status)

        put_auth dmca_request_path(@dmca_request, format: :json), @superadmin, params: { dmca_request: { status: "bogus" }}, reauthenticate: true
        assert_response 422

        put_auth dmca_request_path(@dmca_request, format: :json), @superadmin, params: { dmca_request: "not a hash" }, reauthenticate: true
        assert_response 400
      end

      should "not log a mod action or set a misleading notice when the status does not change" do
        @dmca_request.update!(status: :handled, updater: @superadmin)

        assert_no_difference("ModAction.count") do
          put_auth dmca_request_path(@dmca_request), @superadmin, params: { dmca_request: { status: "handled" }}, reauthenticate: true
        end
        assert_nil(flash[:notice])

        assert_no_difference("ModAction.count") do
          put_auth dmca_request_path(@dmca_request), @superadmin, reauthenticate: true
        end
        assert_nil(flash[:notice])
      end

      should "fail for an invalid status" do
        put_auth dmca_request_path(@dmca_request), @superadmin, params: { dmca_request: { status: "bogus" }}, reauthenticate: true

        assert_redirected_to dmca_requests_path
        assert_equal("Status is not included in the list", flash[:notice])
        assert_equal("pending", @dmca_request.reload.status)
        assert_equal(0, ModAction.count)
      end

      should "require the superadmin to reauthenticate" do
        put_auth dmca_request_path(@dmca_request), @superadmin, params: { dmca_request: { status: "handled" }}

        assert_redirected_to confirm_password_session_path(url: dmca_request_path(@dmca_request))
        assert_equal("pending", @dmca_request.reload.status)
        assert_equal(0, ModAction.count)
      end

      should "not allow admins or anonymous users to update a request" do
        put dmca_request_path(@dmca_request), params: { dmca_request: { status: "handled" }}
        assert_response 403

        put_auth dmca_request_path(@dmca_request), @admin, params: { dmca_request: { status: "handled" }}, reauthenticate: true
        assert_response 403
        assert_equal("pending", @dmca_request.reload.status)
      end
    end

    context "the navbar" do
      should "show the number of pending requests to the superadmin" do
        get_auth posts_path, @superadmin

        assert_response :success
        assert_select "#nav-dmca .badge-blue", text: "1"
      end

      should "show the DMCA link to the superadmin when there are no pending requests" do
        @dmca_request.update!(status: :handled, updater: @superadmin)
        get_auth posts_path, @superadmin

        assert_response :success
        assert_select "#nav-dmca", text: "DMCA"
        assert_select "#nav-dmca .badge-blue", count: 0
      end

      should "not show the DMCA link to admins" do
        get_auth posts_path, @admin

        assert_response :success
        assert_select "#nav-dmca", count: 0
      end
    end

    context "the mod actions for a handled request" do
      setup do
        @dmca_request.update!(status: :handled, updater: @superadmin)
      end

      should "be visible to the superadmin" do
        get_auth mod_actions_path(search: { subject_type: "DmcaRequest", subject_id: @dmca_request.id }), @superadmin, as: :json

        assert_response :success
        assert_equal(["dmca_request_handled"], response.parsed_body.pluck("category"))

        get_auth mod_actions_path, @superadmin
        assert_response :success

        get_auth mod_action_path(ModAction.last), @superadmin, as: :json
        assert_response :success
      end

      should "be hidden from admins" do
        get_auth mod_actions_path, @admin, as: :json

        assert_response :success
        assert_equal(0, response.parsed_body.count)

        get_auth mod_action_path(ModAction.last), @admin, as: :json
        assert_response 403

        get_auth report_path("mod_actions", format: :json, search: { category: "dmca_request_handled" }), @admin
        assert_equal([0], response.parsed_body.pluck("mod_actions"))

        get_auth user_actions_path(search: { model_type: "ModAction" }), @admin, as: :json, reauthenticate: true
        assert_equal(0, response.parsed_body.count)
      end
    end
  end
end
