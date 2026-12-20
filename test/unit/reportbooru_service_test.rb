require "test_helper"

class ReportbooruServiceTest < ActiveSupport::TestCase
  setup do
    @service = ReportbooruService.new(reportbooru_server: "http://localhost:1234")
    @post = create(:post)
    @date = Date.parse("2000-01-01")
  end

  context "#popular_posts" do
    should "return the list of popular posts on success" do
      stub_request(:get, "http://localhost:1234/post_views/rank?date=#{@date}").to_return_json(body: [[@post.id, 100]])

      posts = @service.popular_posts(@date)
      assert_equal([@post], posts)
    end

    should "fall back to the previous day's posts when the day has none yet" do
      stub_request(:get, "http://localhost:1234/post_views/rank?date=#{@date}").to_return_json(body: [])
      stub_request(:get, "http://localhost:1234/post_views/rank?date=#{@date.yesterday}").to_return_json(body: [[@post.id, 100]])

      assert_equal([@post], @service.popular_posts(@date))
    end

    should "return nothing on failure" do
      stub_request(:get, "http://localhost:1234/post_views/rank?date=#{@date}").to_return(status: 500)
      stub_request(:get, "http://localhost:1234/post_views/rank?date=#{@date.yesterday}").to_return(status: 500)

      assert_equal([], @service.popular_posts(@date))
    end

    should "return nothing when the response is null" do
      stub_request(:get, "http://localhost:1234/post_views/rank?date=#{@date}").to_return(body: "null")
      stub_request(:get, "http://localhost:1234/post_views/rank?date=#{@date.yesterday}").to_return(body: "null")

      assert_equal([], @service.popular_posts(@date))
    end
  end

  context "#popular_searches" do
    should "fall back to the previous day's searches when the day has none yet" do
      stub_request(:get, "http://localhost:1234/post_searches/rank?date=#{@date}").to_return_json(body: [])
      stub_request(:get, "http://localhost:1234/post_searches/rank?date=#{@date.yesterday}").to_return_json(body: [["1girl", 100]])

      assert_equal(["1girl"], @service.popular_searches(@date))
    end

    should "return nothing when the response is null" do
      stub_request(:get, "http://localhost:1234/post_searches/rank?date=#{@date}").to_return(body: "null")
      stub_request(:get, "http://localhost:1234/post_searches/rank?date=#{@date.yesterday}").to_return(body: "null")

      assert_equal([], @service.popular_searches(@date))
    end
  end
end
