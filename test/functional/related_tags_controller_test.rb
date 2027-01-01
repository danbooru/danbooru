require "test_helper"

class RelatedTagsControllerTest < ActionDispatch::IntegrationTest
  context "The related tags controller" do
    setup do
      as(create(:user)) { create(:post, tag_string: "copy:touhou") }
    end

    should "return 404 for actions that don't exist" do
      put_auth "/related_tag", create(:user)
      assert_response 404
    end

    context "show action" do
      should "work for .json responses" do
        get related_tag_path(format: :json), params: { query: "touhou" }

        assert_response :success
        assert_equal("touhou", response.parsed_body["query"])
        assert_equal(["touhou"], response.parsed_body["related_tags"].map { |related| related["tag"]["name"] })
      end

      should "return the tags of the matching posts, with similarities of at most 100%" do
        user = create(:user)
        post = create(:post, tag_string: "solo")
        create(:post, tag_string: "solo bbb")
        create(:comment, post: post)
        as(user) { create(:note, post: post) }
        create(:favorite, post: post, user: user)
        as(user) { create(:pool, name: "test_pool", post_ids: [post.id]) }

        # The tag is on one matching post out of one, and on two posts in total.
        expected_tags = [{ "cosine_similarity" => 1 / Math.sqrt(2), "jaccard_similarity" => 0.5, "overlap_coefficient" => 1.0, "frequency" => 1.0 }]

        get related_tag_path(format: :json), params: { query: "comment_count:>0" }
        assert_response :success
        assert_equal(["solo"], response.parsed_body["related_tags"].map { |related_tag| related_tag.dig("tag", "name") })
        assert_equal(expected_tags, response.parsed_body["related_tags"].map { |related_tag| related_tag.except("tag") })

        get related_tag_path(format: :json), params: { query: "ordfav:#{user.name}" }
        assert_response :success
        assert_equal(["solo"], response.parsed_body["related_tags"].map { |related_tag| related_tag.dig("tag", "name") })
        assert_equal(expected_tags, response.parsed_body["related_tags"].map { |related_tag| related_tag.except("tag") })

        get related_tag_path(format: :json), params: { query: "ordpool:test_pool" }
        assert_response :success
        assert_equal(["solo"], response.parsed_body["related_tags"].map { |related_tag| related_tag.dig("tag", "name") })
        assert_equal(expected_tags, response.parsed_body["related_tags"].map { |related_tag| related_tag.except("tag") })
      end

      should "return the tags of a search that combines a count with an image size" do
        post1 = create(:post, tag_string: "aaa bbb")
        post2 = create(:post, tag_string: "aaa")
        create(:post, tag_string: "ccc")
        create(:comment, post: post1)
        create(:comment, post: post2)

        get_auth related_tag_path(format: :json, search: { query: "width:>1 comments:>0" }), create(:user)
        assert_response :success
        assert_equal(2, response.parsed_body["post_count"])
        assert_equal(%w[aaa bbb], response.parsed_body["related_tags"].map { it.dig("tag", "name") }.sort)
      end

      should "ignore array and hash sample size params" do
        get related_tag_path(format: :json), params: { query: "touhou", search_sample_size: ["10"], tag_sample_size: { a: "10" }}
        assert_response :success

        get related_tag_path(format: :json), params: { search: { query: "touhou", search_sample_size: { a: "10" }, tag_sample_size: ["10"] }}
        assert_response :success
      end

      should "work for .js responses for copyright tags without a wiki" do
        get related_tag_path(format: :js), params: { query: "touhou" }, xhr: true
        assert_response :success
        assert_includes(response.body, "all-related-tags-column")
        assert_not_includes(response.body, "wiki-related-tags-column")
      end

      should "work for .js responses for character tags without a wiki" do
        create(:tag, name: "chen", category: TagCategory::CHARACTER)

        get related_tag_path(format: :js), params: { query: "chen" }, xhr: true
        assert_response :success
        assert_includes(response.body, "general-related-tags-column")
        assert_not_includes(response.body, "wiki-related-tags-column")
      end

      should "work for .js responses for character tags with a wiki" do
        create(:tag, name: "chen", category: TagCategory::CHARACTER)
        create(:wiki_page, title: "chen", body: "[[touhou]]")

        get related_tag_path(format: :js), params: { query: "chen" }, xhr: true
        assert_response :success
        assert_includes(response.body, "wiki-related-tags-column")
        assert_includes(response.body, 'data-tag-name=\"touhou\"')
      end

      should "return a 422 error for searches with too many tags" do
        get related_tag_path(format: :json), params: { query: "aaa bbb ccc ddd" }
        assert_response 422
      end

      should "cache .json responses" do
        get related_tag_path(format: :json), params: { query: "touhou" }

        assert_response :success
        assert_equal(4.hours.to_i, response.cache_control[:max_age].to_i)
      end

      should "not use the current user's time zone in publicly cached responses" do
        get related_tag_path(format: :json), params: { query: "touhou" }
        anonymous_results = response.parsed_body

        get_auth related_tag_path(format: :json), create(:user, time_zone: "Asia/Tokyo"), params: { query: "touhou" }

        assert_response :success
        assert_equal(true, response.cache_control[:public])
        assert_equal("touhou", response.parsed_body.dig("tag", "name"))
        assert_equal(anonymous_results, response.parsed_body)
      end

      should "not include the user's rate limit keys in publicly cached responses" do
        Danbooru.config.stubs(:rate_limits_enabled?).returns(true)

        get_auth related_tag_path(format: :json), create(:user), params: { query: "touhou" }

        assert_response :success
        assert_equal(true, response.cache_control[:public])
        assert_nil(response.headers["X-Rate-Limit"])
      end

      should "not publicly cache .json responses when the search times out" do
        PostQuery.any_instance.stubs(:fast_count).returns(nil)

        get related_tag_path(format: :json), params: { query: "touhou" }

        assert_response :success
        assert_not_equal(true, response.cache_control[:public])
      end

      should "not publicly cache searches of the user's private favorites" do
        user = create(:user, enable_private_favorites: true)
        create(:favorite, user: user, post: Post.last)

        get_auth related_tag_path(format: :json), user, params: { query: "fav:#{user.name}" }

        assert_response :success
        assert_equal(["touhou"], response.parsed_body["related_tags"].map { |related_tag| related_tag.dig("tag", "name") })
        assert_not_equal(true, response.cache_control[:public])
      end

      should "not cache error pages" do
        RelatedTagQuery.any_instance.stubs(:related_tags).raises(ActiveRecord::QueryCanceled)

        get related_tag_path(format: :json), params: { query: "touhou" }

        assert_response 500
        assert_not_equal(true, response.cache_control[:public])
        assert_equal(0, response.cache_control[:max_age].to_i)
      end

      should "not cache .json responses for the current user's tags" do
        get related_tag_path(format: :json), params: { user_tags: true }

        assert_response :success
        assert_equal(0, response.cache_control[:max_age].to_i)
      end

      should "not cache .js responses for the current user's tags" do
        user = create(:user, favorite_tags: "touhou")

        get_auth related_tag_path(format: :js), user, params: { user_tags: true }, xhr: true
        assert_response :success
        assert_not_equal(true, response.cache_control[:public])
        assert_equal(0, response.cache_control[:max_age].to_i)
        assert_match(/frequent-related-tags-column/, response.body)

        get_auth related_tag_path(format: :js), user, params: { user_tags: "" }, xhr: true
        assert_response :success
        assert_not_equal(true, response.cache_control[:public])
        assert_equal(0, response.cache_control[:max_age].to_i)
      end

      should "not cache .html responses" do
        get related_tag_path, params: { query: "touhou" }

        assert_response :success
        assert_equal(0, response.cache_control[:max_age].to_i)
      end

      should "be rate limited" do
        user = create(:user)
        Danbooru.config.stubs(:rate_limits_enabled?).returns(true)
        create(:rate_limit, action: "related_tags:show", key: user.cache_key, limited: true)

        get_auth related_tag_path(format: :json), user, params: { query: "touhou" }

        assert_response 429
      end

      should "return 400 for a media_asset_id param that is an array or hash" do
        get related_tag_path(format: :json), params: { media_asset_id: [create(:media_asset).id] }
        assert_response 400

        get related_tag_path(format: :json), params: { media_asset_id: { a: create(:media_asset).id }}
        assert_response 400
      end

      should "select the category and order that were searched for in the form" do
        as(create(:user)) { create(:post, tag_string: "copy:touhou char:chen") }

        get related_tag_path, params: { search: { query: "touhou", category: "Character", order: "Cosine" }}

        assert_response :success
        assert_select "tbody tr", count: 1, text: /chen/
        assert_select "select[name='search[category]'] option[selected]", text: "Character"
        assert_select "select[name='search[order]'] option[selected]", text: "Cosine"
      end

      should "calculate the related tags from every matching post when the search has a limit" do
        create(:post, tag_string: "aaa bbb")
        create(:post, tag_string: "aaa ccc")

        get related_tag_path(format: :json), params: { query: "aaa limit:1" }

        assert_response :success
        assert_equal({ "aaa" => 1.0, "bbb" => 0.5, "ccc" => 0.5 }, response.parsed_body["related_tags"].to_h { [it.dig("tag", "name"), it["frequency"]] })
      end

      should "include the related tags in .xml responses" do
        create(:post, tag_string: "aaa bbb")
        create(:post, tag_string: "aaa ccc")

        get related_tag_path(format: :xml), params: { query: "aaa" }

        assert_response :success
        assert_equal("aaa", response.parsed_body.at("/related-tag-query/tag/name").text)
        assert_equal(%w[aaa bbb ccc], response.parsed_body.xpath("/related-tag-query/related-tags/related-tag/tag/name").map(&:text))
        assert_equal(%w[1.0 0.5 0.5], response.parsed_body.xpath("/related-tag-query/related-tags/related-tag/frequency").map(&:text))
      end
    end
  end
end
