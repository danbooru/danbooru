require "test_helper"

class WebhooksControllerTest < ActionDispatch::IntegrationTest
  def sparkpost_event(type, rcpt_to, **attributes)
    { msys: { message_event: { type: type, rcpt_to: rcpt_to, **attributes }}}
  end

  def post_sparkpost(events, password: "secret", body: events.to_json)
    headers = { "Content-Type" => "application/json" }
    headers["Authorization"] = ActionController::HttpAuthentication::Basic.encode_credentials("sparkpost", password) if password
    post receive_webhooks_path(source: "sparkpost"), params: body, headers: headers
  end

  context "The webhooks controller" do
    should "return 404 for actions that don't exist" do
      get "/webhooks/1"
      assert_response 404

      get "/webhooks"
      assert_response 404
    end

    context "receive action" do
      context "for a request from an unrecognized source" do
        should "fail" do
          post receive_webhooks_path(source: "blah")
          assert_response 400
        end
      end

      context "for a request from a payment processor" do
        should "fail" do
          post receive_webhooks_path(source: "stripe")
          assert_response 400

          post receive_webhooks_path(source: "shopify")
          assert_response 400
        end
      end

      context "for a request from SparkPost" do
        setup do
          Danbooru.config.stubs(:email_webhook_password).returns("secret")
          @user = create(:user, receive_email_notifications: true, email_address: build(:email_address, address: "Foo.Bar@gmail.com"))
        end

        should "mark the address undeliverable for a hard bounce" do
          post_sparkpost([sparkpost_event("bounce", "foo.bar@gmail.com", bounce_class: "10")])

          assert_response 200
          assert_equal(false, @user.email_address.reload.is_deliverable)
          assert_no_enqueued_jobs
        end

        should "mark the address undeliverable for an out-of-band hard bounce" do
          post_sparkpost([sparkpost_event("out_of_band", "foo.bar@gmail.com", bounce_class: "30")])

          assert_response 200
          assert_equal(false, @user.email_address.reload.is_deliverable)
        end

        should "ignore soft bounces and admin failures" do
          post_sparkpost([
            sparkpost_event("bounce", "foo.bar@gmail.com", bounce_class: "22"),
            sparkpost_event("bounce", "foo.bar@gmail.com", bounce_class: "25"),
            sparkpost_event("policy_rejection", "foo.bar@gmail.com", bounce_class: "25"),
          ])

          assert_response 200
          assert_equal(true, @user.email_address.reload.is_deliverable)
        end

        should "turn off email notifications for a spam complaint" do
          post_sparkpost([sparkpost_event("spam_complaint", "foo.bar@gmail.com")])

          assert_response 200
          assert_equal(false, @user.reload.receive_email_notifications)
          assert_equal(true, @user.email_address.reload.is_deliverable)
        end

        should "ignore events for addresses that don't belong to anyone" do
          post_sparkpost([sparkpost_event("bounce", "nobody@gmail.com", bounce_class: "10"), sparkpost_event("spam_complaint", "nobody@gmail.com")])

          assert_response 200
          assert_equal(true, @user.email_address.reload.is_deliverable)
          assert_equal(true, @user.reload.receive_email_notifications)
        end

        should "process the rest of the batch after an event for an address with an empty name" do
          post_sparkpost([sparkpost_event("bounce", "+@gmail.com", bounce_class: "10"), sparkpost_event("bounce", "foo.bar@gmail.com", bounce_class: "10")])

          assert_response 200
          assert_equal(false, @user.email_address.reload.is_deliverable)
        end

        should "ignore events for other addresses that normalize to the user's address" do
          yahoo_user = create(:user, receive_email_notifications: true, email_address: build(:email_address, address: "foo@yahoo.com"))

          post_sparkpost([
            sparkpost_event("bounce", "foobar@gmail.com", bounce_class: "10"),
            sparkpost_event("bounce", "foo.bar+x@gmail.com", bounce_class: "10"),
            sparkpost_event("out_of_band", "foobar@googlemail.com", bounce_class: "30"),
            sparkpost_event("bounce", "foo-x@yahoo.com", bounce_class: "10"),
            sparkpost_event("spam_complaint", "foo.bar+x@gmail.com"),
            sparkpost_event("spam_complaint", "foo-x@yahoo.com"),
          ])

          assert_response 200
          assert_equal(true, @user.email_address.reload.is_deliverable)
          assert_equal(true, @user.reload.receive_email_notifications)
          assert_equal(true, yahoo_user.email_address.reload.is_deliverable)
          assert_equal(true, yahoo_user.reload.receive_email_notifications)
        end

        should "ignore other events and malformed events" do
          post_sparkpost([
            sparkpost_event("delivery", "foo.bar@gmail.com"),
            sparkpost_event("bounce", ["foo.bar@gmail.com"], bounce_class: "10"),
            sparkpost_event("bounce", { x: 1 }, bounce_class: "10"),
            sparkpost_event("bounce", nil, bounce_class: "10"),
            sparkpost_event("bounce", "", bounce_class: "10"),
            { msys: { track_event: { type: "click", rcpt_to: "foo.bar@gmail.com" }}},
            { msys: { message_event: "bounce" }},
            { msys: "bounce" },
            {},
            "bounce",
            nil,
          ])

          assert_response 200
          assert_equal(true, @user.email_address.reload.is_deliverable)
        end

        should "ignore huge and Unicode addresses" do
          post_sparkpost([
            sparkpost_event("bounce", "#{"a" * 10_000}@gmail.com", bounce_class: "10"),
            sparkpost_event("bounce", "fóo.bär@gmail.com", bounce_class: "10"),
            sparkpost_event("bounce", "foo.bar@gmail.com\nfoo@gmail.com", bounce_class: "10"),
          ])

          assert_response 200
          assert_equal(true, @user.email_address.reload.is_deliverable)
        end

        should "update users whose saved settings are invalid" do
          broken_user = create(:user, receive_email_notifications: true, email_address: build(:email_address, address: "broken@gmail.com"))
          broken_user.update_columns(per_page: 0) # rubocop:disable Rails/SkipsModelValidations -- simulate a value saved before validation

          post_sparkpost([sparkpost_event("spam_complaint", "broken@gmail.com"), sparkpost_event("bounce", "foo.bar@gmail.com", bounce_class: "10")])

          assert_response 200
          assert_equal(false, broken_user.reload.receive_email_notifications)
          assert_equal(false, @user.email_address.reload.is_deliverable)
        end

        context "metrics" do
          setup { ApplicationMetrics.reset_metrics }
          teardown { ApplicationMetrics.reset_metrics }

          should "count events by type and mailer" do
            post_sparkpost([
              sparkpost_event("injection", "foo.bar@gmail.com", campaign_id: "dmail_notice"),
              sparkpost_event("delivery", "foo.bar@gmail.com", campaign_id: "dmail_notice"),
              sparkpost_event("delivery", "nobody@gmail.com", campaign_id: "dmail_notice"),
              sparkpost_event("delay", "foo.bar@gmail.com", campaign_id: "password_reset"),
              sparkpost_event("bounce", "foo.bar@gmail.com", campaign_id: "password_reset", bounce_class: "10"),
              sparkpost_event("out_of_band", "foo.bar@gmail.com", campaign_id: "password_reset", bounce_class: "22"),
              sparkpost_event("spam_complaint", "foo.bar@gmail.com", campaign_id: "dmail_notice"),
              sparkpost_event("policy_rejection", "foo.bar@gmail.com", campaign_id: "dmail_notice"),
              sparkpost_event("generation_failure", "foo.bar@gmail.com"),
            ])

            assert_response 200
            assert_equal(1, ApplicationMetrics[:rails_email_events_total][provider: "sparkpost", type: "sent", mailer: "dmail_notice"].value)
            assert_equal(2, ApplicationMetrics[:rails_email_events_total][provider: "sparkpost", type: "delivered", mailer: "dmail_notice"].value)
            assert_equal(1, ApplicationMetrics[:rails_email_events_total][provider: "sparkpost", type: "delayed", mailer: "password_reset"].value)
            assert_equal(1, ApplicationMetrics[:rails_email_events_total][provider: "sparkpost", type: "hard_bounce", mailer: "password_reset"].value)
            assert_equal(1, ApplicationMetrics[:rails_email_events_total][provider: "sparkpost", type: "soft_bounce", mailer: "password_reset"].value)
            assert_equal(1, ApplicationMetrics[:rails_email_events_total][provider: "sparkpost", type: "spam_complaint", mailer: "dmail_notice"].value)
            assert_equal(1, ApplicationMetrics[:rails_email_events_total][provider: "sparkpost", type: "rejected", mailer: "dmail_notice"].value)
            assert_equal(1, ApplicationMetrics[:rails_email_events_total][provider: "sparkpost", type: "rejected", mailer: "other"].value)
          end

          should "count events with a malformed mailer as other" do
            post_sparkpost([
              sparkpost_event("delivery", "foo.bar@gmail.com", campaign_id: "<b>dmail</b>"),
              sparkpost_event("delivery", "foo.bar@gmail.com", campaign_id: "a" * 100),
              sparkpost_event("delivery", "foo.bar@gmail.com", campaign_id: ["dmail_notice"]),
            ])

            assert_response 200
            assert_equal(3, ApplicationMetrics[:rails_email_events_total][provider: "sparkpost", type: "delivered", mailer: "other"].value)
            assert_equal(1, ApplicationMetrics[:rails_email_events_total].values.size)
          end

          should "not count unknown events" do
            post_sparkpost([sparkpost_event("open", "foo.bar@gmail.com"), { msys: { track_event: { type: "click", rcpt_to: "foo.bar@gmail.com" }}}])

            assert_response 200
            assert_empty(ApplicationMetrics[:rails_email_events_total].values)
          end
        end

        should "accept SparkPost's test batch when the webhook is created" do
          post_sparkpost([{ msys: {}}])
          assert_response 200

          post_sparkpost([])
          assert_response 200
        end

        should "fail for a body that isn't a batch of events" do
          post_sparkpost(nil, body: { msys: {}}.to_json)
          assert_response 400

          post receive_webhooks_path(source: "sparkpost"), params: "not json", headers: { "Content-Type" => "text/plain", "Authorization" => ActionController::HttpAuthentication::Basic.encode_credentials("sparkpost", "secret") }
          assert_response 400

          post receive_webhooks_path(source: "sparkpost"), params: ("[" * 1000) + ("]" * 1000), headers: { "Content-Type" => "text/plain", "Authorization" => ActionController::HttpAuthentication::Basic.encode_credentials("sparkpost", "secret") }
          assert_response 400
        end

        should "fail without the right password" do
          post_sparkpost([sparkpost_event("bounce", "foo.bar@gmail.com", bounce_class: "10")], password: "wrong")
          assert_response 401

          post_sparkpost([sparkpost_event("bounce", "foo.bar@gmail.com", bounce_class: "10")], password: nil)
          assert_response 401

          post receive_webhooks_path(source: "sparkpost"), params: [].to_json, headers: { "Content-Type" => "application/json", "Authorization" => "Basic #{Base64.strict_encode64("secret")}" }
          assert_response 401

          assert_equal(true, @user.email_address.reload.is_deliverable)
        end

        should "fail when the webhook password isn't configured" do
          Danbooru.config.stubs(:email_webhook_password).returns(nil)
          post_sparkpost([sparkpost_event("bounce", "foo.bar@gmail.com", bounce_class: "10")], password: "")

          assert_response 400
          assert_equal(true, @user.email_address.reload.is_deliverable)
        end
      end
    end
  end
end
