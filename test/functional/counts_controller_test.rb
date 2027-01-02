require "test_helper"

class CountsControllerTest < ActionDispatch::IntegrationTest
  context "The counts commentary controller" do
    should "return 404 for actions that don't exist" do
      get "/counts"
      assert_response 404

      get "/counts/1"
      assert_response 404
    end

    context "posts action" do
      should "render" do
        create(:post, tag_string: "aaa")
        get posts_counts_path(tags: "aaa")

        assert_response :success
        assert_select "#a-posts", text: /Post count for aaa:\s+1/
      end

      should "render for json" do
        create(:post, tag_string: "aaa")
        get posts_counts_path(format: :json, tags: "aaa")

        assert_response :success
        assert_equal({ "counts" => { "posts" => 1 }}, response.parsed_body)
      end

      should "render for xml" do
        create(:post, tag_string: "aaa")
        get posts_counts_path(format: :xml, tags: "aaa")

        assert_response :success
        assert_equal("1", response.parsed_body.at_xpath("/counts/posts").text)
      end

      should "count each post once when a metatag is repeated" do
        user = create(:gold_user)
        posts = create_list(:post, 2)
        posts.each { |post| create(:favorite, post: post, user: user) }
        create(:favorite, post: posts.first)
        create(:comment, post: posts.first)

        get_auth posts_counts_path(format: :json, tags: "ordfav:#{user.name} ordfav:#{user.name}"), user
        assert_equal(2, response.parsed_body.dig("counts", "posts"))

        get_auth posts_counts_path(format: :json, tags: "comment_count:1 comment_count:1"), user
        assert_equal(1, response.parsed_body.dig("counts", "posts"))
      end

      should "return 400 for a tags param that isn't a string" do
        get posts_counts_path(format: :json, tags: ["aaa"])
        assert_response 400

        get posts_counts_path(format: :json, tags: { a: "aaa" })
        assert_response 400

        get "/counts/posts.json?tags[]"
        assert_response 400
      end

      should "return a 422 error for searches with too many tags" do
        get posts_counts_path(format: :json, tags: "a b c d")
        assert_response 422

        get_auth posts_counts_path(format: :json, tags: "a b c d"), create(:user)
        assert_response 422
      end

      should "limit anonymous users to 2 tags" do
        get posts_counts_path(format: :json, tags: "a b c")
        assert_response 422

        get posts_counts_path(format: :json, tags: "a b")
        assert_response :success
      end

      should "limit members to 3 tags" do
        get_auth posts_counts_path(format: :json, tags: "a b c d"), create(:user)
        assert_response 422

        get_auth posts_counts_path(format: :json, tags: "a b c"), create(:user)
        assert_response :success
      end

      should "allow searches with more tags for users with a higher tag limit" do
        get_auth posts_counts_path(format: :json, tags: "a b c d"), create(:platinum_user)
        assert_response :success
      end

      should "ignore skip_cache for non-builders" do
        user = create(:gold_user)
        get_auth posts_counts_path(format: :json, tags: "touhou solo", skip_cache: "true"), user
        assert_equal(0, response.parsed_body.dig("counts", "posts"))

        create(:post, tag_string: "touhou solo")
        get_auth posts_counts_path(format: :json, tags: "touhou solo", skip_cache: "true"), user
        assert_equal(0, response.parsed_body.dig("counts", "posts"))
      end

      should "ignore estimate_count for non-builders" do
        create(:tag, name: "touhou", post_count: 1000) # The estimate is 1000, and the exact count is 0.

        get posts_counts_path(format: :json, tags: "touhou", estimate_count: "false")
        assert_response :success
        assert_equal(1000, response.parsed_body.dig("counts", "posts"))

        get_auth posts_counts_path(format: :json, tags: "touhou", estimate_count: "false"), create(:gold_user)
        assert_response :success
        assert_equal(1000, response.parsed_body.dig("counts", "posts"))
      end

      should "respect estimate_count for builders" do
        create(:tag, name: "touhou", post_count: 1000)

        get_auth posts_counts_path(format: :json, tags: "touhou", estimate_count: "false"), create(:builder)
        assert_response :success
        assert_equal(0, response.parsed_body.dig("counts", "posts"))
      end

      should "respect skip_cache for builders" do
        user = create(:builder)
        get_auth posts_counts_path(format: :json, tags: "touhou", estimate_count: "false"), user
        assert_equal(0, response.parsed_body.dig("counts", "posts"))

        create(:post, tag_string: "touhou")
        get_auth posts_counts_path(format: :json, tags: "touhou", estimate_count: "false"), user
        assert_equal(0, response.parsed_body.dig("counts", "posts"))

        get_auth posts_counts_path(format: :json, tags: "touhou", estimate_count: "false", skip_cache: "true"), user
        assert_equal(1, response.parsed_body.dig("counts", "posts"))
      end

      should "ignore estimate_count and skip_cache params that are arrays or hashes" do
        create(:tag, name: "touhou", post_count: 1000) # The estimate is 1000, and the exact count is 0.

        get_auth posts_counts_path(format: :json, tags: "touhou", estimate_count: ["false"], skip_cache: ["true"]), create(:builder)
        assert_response :success
        assert_equal(1000, response.parsed_body.dig("counts", "posts"))

        get_auth posts_counts_path(format: :json, tags: "touhou", estimate_count: { a: "false" }, skip_cache: { a: "true" }), create(:builder)
        assert_response :success
        assert_equal(1000, response.parsed_body.dig("counts", "posts"))

        get_auth posts_counts_path(format: :json, tags: "touhou", estimate_count: "false"), create(:builder)
        assert_response :success
        assert_equal(0, response.parsed_body.dig("counts", "posts"))
      end

      should "be rate limited" do
        user = create(:user)
        Danbooru.config.stubs(:rate_limits_enabled?).returns(true)
        create(:rate_limit, action: "counts:posts", key: user.cache_key, limited: true)

        get_auth posts_counts_path(format: :json, tags: "touhou"), user

        assert_response 429
      end

      should "not share the cached count of a disapproved:<user> search between approvers" do
        disapprover = create(:approver)
        post = create(:post, tag_string: "bkub", is_pending: true)
        create(:post_disapproval, user: disapprover, post: post)
        tags = "bkub disapproved:#{disapprover.name}"

        get_auth posts_counts_path(format: :json, tags: tags), disapprover
        assert_equal(1, response.parsed_body.dig("counts", "posts"))

        get_auth posts_counts_path(format: :json, tags: tags), create(:approver)
        assert_equal(0, response.parsed_body.dig("counts", "posts"))

        get_auth posts_counts_path(format: :json, tags: tags), create(:user)
        assert_equal(0, response.parsed_body.dig("counts", "posts"))
      end

      should "not share the cached count of a search for private favorites with other users" do
        owner = create(:private_favorite, post: create(:post, tag_string: "bkub")).user
        tags = "bkub fav:#{owner.name}"

        get_auth posts_counts_path(format: :json, tags: tags), owner
        assert_equal(1, response.parsed_body.dig("counts", "posts"))

        get_auth posts_counts_path(format: :json, tags: tags), create(:gold_user)
        assert_equal(0, response.parsed_body.dig("counts", "posts"))

        get posts_counts_path(format: :json, tags: tags)
        assert_equal(0, response.parsed_body.dig("counts", "posts"))
      end

      should "not share the cached count of a date: search between users in different time zones" do
        # 2026-11-21 05:00 in Tokyo, 2026-11-20 15:00 in New York.
        create(:post, created_at: Time.utc(2026, 11, 20, 20, 0))

        get_auth posts_counts_path(format: :json, tags: "date:2026-11-21"), create(:user, time_zone: "Asia/Tokyo")
        assert_equal(1, response.parsed_body.dig("counts", "posts"))

        get_auth posts_counts_path(format: :json, tags: "date:2026-11-21"), create(:user, time_zone: "Eastern Time (US & Canada)")
        assert_equal(0, response.parsed_body.dig("counts", "posts"))
      end
    end
  end
end
