require "test_helper"

class CloudflareServiceTest < ActiveSupport::TestCase
  context "#purge_cache" do
    should "make calls to cloudflare's api" do
      url = "http://www.example.com/file.jpg"
      stub_request(:delete, "https://api.cloudflare.com/client/v4/zones/123/purge_cache").with(body: { files: [url] }).to_return_json(body: { success: true })

      @cloudflare = CloudflareService.new(zone: "123", api_token: "foo")
      response = @cloudflare.purge_cache([url])
      assert_equal(200, response.status)
    end
  end
end
