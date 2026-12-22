require "test_helper"

class IqdbRemovePostJobTest < ActiveJob::TestCase
  context "IqdbRemovePostJob" do
    setup do
      Danbooru.config.stubs(:iqdb_url).returns("http://localhost:5588")
    end

    should "retry when IQDB is unavailable" do
      stub_request(:delete, "http://localhost:5588/images/1234").to_raise(HTTP::ConnectionError).then.to_return_json(body: {})

      perform_enqueued_jobs { IqdbRemovePostJob.perform_later(1234) }

      assert_requested(:delete, "http://localhost:5588/images/1234", times: 2)
    end
  end
end
