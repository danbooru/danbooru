require "test_helper"

class IqdbAddPostJobTest < ActiveJob::TestCase
  context "IqdbAddPostJob" do
    setup do
      Danbooru.config.stubs(:iqdb_url).returns("http://localhost:5588")
      @post = create(:post_with_file, filename: "jpg/test.jpg")
    end

    should "retry when IQDB is unavailable" do
      stub_request(:post, "http://localhost:5588/images/#{@post.id}").to_raise(HTTP::ConnectionError).then.to_return_json(body: {})

      perform_enqueued_jobs { IqdbAddPostJob.perform_later(@post) }

      assert_requested(:post, "http://localhost:5588/images/#{@post.id}", times: 2)
    end

    should "not retry when IQDB can't read the image" do
      stub_request(:post, "http://localhost:5588/images/#{@post.id}").to_return_json(status: 500, body: { exception: "iqdb::image_error", message: "Could not read image." })

      assert_no_enqueued_jobs(only: IqdbAddPostJob) do
        assert_raises(IqdbClient::Error) { IqdbAddPostJob.perform_now(@post) }
      end
    end
  end
end
