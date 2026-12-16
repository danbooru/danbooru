require "test_helper"

class ReportbooruServiceTest < ActiveSupport::TestCase
  setup do
    @service = ReportbooruService.new(reportbooru_server: "http://localhost:1234")
    @post = create(:post)
    @date = Date.parse("2000-01-01")
  end

  context "#popular_posts" do
    should "return the list of popular posts on success" do
      mock_post_view_rankings(@date, [[@post.id, 100]])

      posts = @service.popular_posts(@date)
      assert_equal([@post], posts)
    end

    should "fall back to the previous day's posts when the day has none yet" do
      mock_post_view_rankings(@date, [])
      mock_post_view_rankings(@date.yesterday, [[@post.id, 100]])

      assert_equal([@post], @service.popular_posts(@date))
    end

    should "return nothing on failure" do
      Danbooru::Http.any_instance.expects(:get).with("http://localhost:1234/post_views/rank?date=#{@date}").returns(HTTP::Response.new(status: 500, body: "", version: "1.1", request: nil))
      Danbooru::Http.any_instance.expects(:get).with("http://localhost:1234/post_views/rank?date=#{@date.yesterday}").returns(HTTP::Response.new(status: 500, body: "", version: "1.1", request: nil))

      assert_equal([], @service.popular_posts(@date))
    end

    should "return nothing when the response is null" do
      Danbooru::Http.any_instance.expects(:get).with("http://localhost:1234/post_views/rank?date=#{@date}").returns(HTTP::Response.new(status: 200, body: "null", version: "1.1", request: nil))
      Danbooru::Http.any_instance.expects(:get).with("http://localhost:1234/post_views/rank?date=#{@date.yesterday}").returns(HTTP::Response.new(status: 200, body: "null", version: "1.1", request: nil))

      assert_equal([], @service.popular_posts(@date))
    end
  end

  context "#popular_searches" do
    should "fall back to the previous day's searches when the day has none yet" do
      mock_post_search_rankings(@date, [])
      mock_post_search_rankings(@date.yesterday, [["1girl", 100]])

      assert_equal(["1girl"], @service.popular_searches(@date))
    end

    should "return nothing when the response is null" do
      Danbooru::Http.any_instance.expects(:get).with("http://localhost:1234/post_searches/rank?date=#{@date}").returns(HTTP::Response.new(status: 200, body: "null", version: "1.1", request: nil))
      Danbooru::Http.any_instance.expects(:get).with("http://localhost:1234/post_searches/rank?date=#{@date.yesterday}").returns(HTTP::Response.new(status: 200, body: "null", version: "1.1", request: nil))

      assert_equal([], @service.popular_searches(@date))
    end
  end
end
