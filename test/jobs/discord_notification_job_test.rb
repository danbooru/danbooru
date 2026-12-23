require "test_helper"

class DiscordNotificationJobTest < ActiveJob::TestCase
  context "DiscordNotificationJob" do
    setup do
      Danbooru.config.stubs(:discord_webhook_id).returns("1234")
      Danbooru.config.stubs(:discord_webhook_secret).returns("secret")
      @forum_post = create(:forum_post)
    end

    should "retry if Discord is down or rate limited" do
      stub_request(:post, %r{\Ahttps://discord\.com/api/webhooks/1234/secret}).to_timeout.then.to_return(status: 429).then.to_return_json(body: {})

      perform_enqueued_jobs { DiscordNotificationJob.perform_later(forum_post: @forum_post) }

      assert_performed_jobs(3, only: DiscordNotificationJob)
    end

    should "post the message as plain Markdown, shortened to the most Discord allows" do
      stub_request(:post, %r{\Ahttps://discord\.com/api/webhooks/1234/secret}).to_return_json(body: {})
      @forum_post.update!(body: "[b]long_hair[/b] #{"x" * 3000}")
      DiscordNotificationJob.perform_now(forum_post: @forum_post)

      assert_requested(:post, %r{\Ahttps://discord\.com/api/webhooks/1234/secret}) do |request|
        description = JSON.parse(request.body).dig("embeds", 0, "description")
        description.start_with?("long\\_hair xxx") && description.length == 2000
      end
    end

    should "fail without retrying if Discord rejects the message" do
      stub_request(:post, %r{\Ahttps://discord\.com/api/webhooks/1234/secret}).to_return(status: 404)

      DiscordNotificationJob.perform_later(forum_post: @forum_post)
      assert_raises(DiscordWebhookService::Error) { perform_enqueued_jobs(only: DiscordNotificationJob) }

      assert_performed_jobs(1, only: DiscordNotificationJob)
    end
  end
end
