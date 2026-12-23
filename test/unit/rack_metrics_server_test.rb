require "test_helper"

class RackMetricsServerTest < ActiveSupport::TestCase
  def get(path)
    Rack::MockRequest.new(RackMetricsServer.new).get(path)
  end

  context "RackMetricsServer" do
    should "return an empty response for health checks" do
      assert_equal([200, ""], [get("/up").status, get("/up").body])
      assert_equal(200, get("/health").status)
      assert_equal(200, get("/healthz").status)
    end

    should "return the metrics for the current process" do
      response = get("/metrics")

      assert_equal(200, response.status)
      assert_equal("text/plain", response.content_type)
      assert_match(/^ruby_pid(\{.*\})? #{Process.pid}$/, response.body)
      assert_equal(200, get("/metrics/instance").status)
    end

    should "return a 404 error for other paths" do
      assert_equal([404, ""], [get("/").status, get("/").body])
    end
  end
end
