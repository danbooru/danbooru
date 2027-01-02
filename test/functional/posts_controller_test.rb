require "test_helper"

class PostsControllerTest < ActionDispatch::IntegrationTest
  def assert_seo_canonical_url_equals(expected)
    assert_equal(expected, response.parsed_body.css("link[rel=canonical]").attribute("href").value)
  end

  def assert_post_source_equals(expected_source, source_url, page_url = nil)
    post = create_post!(source_url: source_url, page_url: page_url)

    assert_response :redirect
    assert_equal(expected_source, post.source)
  end

  def create_post!(user: create(:user), media_asset: build(:media_asset), rating: "q", tag_string: "tagme", source_url: nil, page_url: nil, **params)
    upload = build(:upload, uploader: user, media_asset_count: 1, status: "completed")
    asset = create(:upload_media_asset, upload: upload, media_asset: media_asset, **{ source_url: source_url, page_url: page_url }.compact_blank)

    RateLimit.delete_all
    post_auth posts_path, user, params: { upload_media_asset_id: asset.id, post: { rating: rating, source: asset.canonical_url, tag_string: tag_string, **params }}

    Post.last
  end

  def search_ids(tags, user: create(:gold_user), **params)
    get_auth posts_path(format: :json, tags: tags, **params), user
    assert_response :success
    response.parsed_body.pluck("id")
  end

  context "The posts controller" do
    setup do
      @user = travel_to(1.month.ago) { create(:user) }
      @post = as(@user) { create(:post, tag_string: "aaaa") }
      Danbooru.config.stubs(:canonical_url).returns("http://www.example.com")
    end

    should "return 404 for actions that don't exist" do
      get_auth "/posts/new", @user
      assert_response 404
    end

    context "index action" do
      setup do
        Danbooru.config.stubs(:reportbooru_server).returns("http://localhost:1234")
        stub_request(:get, "http://localhost:1234/post_searches/rank?date=#{Time.zone_default.today}").to_return_json(body: [["1girl", 100], ["original", 50]])
        stub_request(:get, "http://localhost:1234/post_searches/rank?date=#{Time.zone_default.yesterday}").to_return_json(body: [["1girl", 100], ["original", 50]])
        create_list(:post, 2)
      end

      should "render the quick edit form buttons for Gold users" do
        get_auth posts_path, create(:gold_user)
        assert_response :success
        assert_select "#quick-edit-form input.button-primary[type=submit][value=Update]"
        assert_select "#quick-edit-form button.button-outline-primary[type=button][name=cancel]", text: "Cancel"
      end

      should "not render the quick edit form for Members" do
        get_auth posts_path, create(:member_user)
        assert_response :success
        assert_select "#mode-box", count: 0
        assert_select "#quick-edit-form", count: 0
      end

      should "highlight Posts in the navbar" do
        get posts_path

        assert_response :success
        assert_select "#main-menu .current", count: 1
        assert_select "#nav-posts.current"
      end

      context "the page layout" do
        should "link to the site's source code, Twitter, and Discord" do
          Danbooru.config.stubs(:source_code_url).returns("https://github.com/example/booru")
          Danbooru.config.stubs(:twitter_username).returns("examplebooru")
          Danbooru.config.stubs(:discord_server_url).returns("https://discord.gg/example")
          get posts_path

          assert_response :success
          assert_select "#page-footer a[href='https://github.com/example/booru']"
          assert_select "#page-footer a[href='https://twitter.com/examplebooru']"
          assert_select "#page-footer a[href='https://discord.gg/example']"
          assert_select "meta[name='twitter:site'][content='@examplebooru']"
        end

        should "not have social links when they aren't configured" do
          Danbooru.config.stubs(:source_code_url).returns(nil)
          get posts_path

          assert_response :success
          assert_select "#page-footer .social-icon", count: 0
          assert_select "meta[name='twitter:site']", count: 0
        end

        should "not use a mobile viewport for users with desktop mode enabled" do
          get_auth posts_path, @user
          assert_select "meta[name=viewport]"

          @user.update!(enable_desktop_mode: true)
          get_auth posts_path, @user
          assert_response :success
          assert_select "meta[name=viewport]", count: 0
        end

        should "only follow the system's dark mode for users with the auto theme" do
          get_auth posts_path, @user
          assert_match(/prefers-color-scheme/, response.body)

          @user.update!(theme: "dark")
          get_auth posts_path, @user
          assert_response :success
          assert_select "body[data-current-user-theme=dark]"
          assert_no_match(/prefers-color-scheme/, response.body)
        end

        should "use the Halloween themes on Halloween" do
          Danbooru.config.stubs(:enable_easter_eggs?).returns(true)
          stub_request(:get, %r{\Ahttp://localhost:1234/post_searches/rank}).to_return_json(body: [])

          travel_to(Time.zone.local(2022, 10, 30, 12)) { get posts_path }
          assert_response :success
          assert_no_match(/halloween_night/, response.body)

          travel_to(Time.zone.local(2022, 10, 31, 12)) { get posts_path }
          assert_response :success
          assert_match(/halloween_night/, response.body)
        end

        should "use the site's tagline in the title of the home page" do
          Danbooru.config.stubs(:app_name).returns("Examplebooru")
          get posts_path
          assert_select "title", text: "Examplebooru"

          Danbooru.config.stubs(:site_tagline).returns("Anime Image Board")
          get posts_path
          assert_select "title", text: "Examplebooru: Anime Image Board"
        end
      end

      context "the Reportbooru beacon" do
        setup do
          Danbooru.config.stubs(:reportbooru_key).returns("secret")
        end

        should "count searches for a single tag" do
          get posts_path(tags: "aaaa")

          assert_response :success
          assert_select "meta[name=reportbooru-beacon][content='http://localhost:1234/post_searches']"
        end

        should "count searches with no results as missed searches" do
          get posts_path(tags: "nonexistent")

          assert_response :success
          assert_select "meta[name=reportbooru-beacon][content='http://localhost:1234/missed_searches']"
        end

        should "count searches for a single tag with a search operator" do
          get posts_path(tags: "~aaaa")
          assert_response :success
          assert_select "meta[name=reportbooru-beacon][content='http://localhost:1234/post_searches']"

          get posts_path(tags: "(aaaa)")
          assert_response :success
          assert_select "meta[name=reportbooru-beacon][content='http://localhost:1234/post_searches']"
        end

        should "not count other searches or later pages" do
          get posts_path(tags: "aaaa rating:s")
          assert_response :success
          assert_select "meta[name=reportbooru-beacon]", count: 0

          get posts_path(tags: "aaaa", page: 2)
          assert_response :success
          assert_select "meta[name=reportbooru-beacon]", count: 0
        end
      end

      should "link to the popular pages when searching for order:rank" do
        get posts_path(tags: "order:rank")
        assert_response :success
        assert_select "#related-list a[href=?]", popular_explore_posts_path, text: "Popular"
        assert_select "#related-list a[href=?]", searches_explore_posts_path, text: "Searches"
        assert_select "#related-list a[href=?]", viewed_explore_posts_path, text: "Viewed"

        get posts_path(tags: "aaaa")
        assert_response :success
        assert_select "#related-list a", text: "Popular", count: 0
      end

      should "render for order:modqueue and order:disapproved" do
        get posts_path(tags: "order:modqueue")
        assert_response :success

        get posts_path(tags: "order:disapproved")
        assert_response :success
      end

      should "sort by a count when also searching by image size" do
        post1 = create(:post)
        post2 = create(:post)
        create(:comment, post: post1)
        create_list(:comment, 2, post: post2)

        get posts_path(tags: "comment_count:>0 width:>0 order:comment_count")
        assert_response :success
        assert_equal([post2, post1].map { it.id.to_s }, css_select(".post-preview").pluck("data-id"))

        get posts_path(tags: "comment_count:>0 width:>0 order:comment_count_asc")
        assert_response :success
        assert_equal([post1, post2].map { it.id.to_s }, css_select(".post-preview").pluck("data-id"))
      end

      should "sort by order:modqueue and order:disapproved when also searching by a count and image size" do
        post1 = create(:pending_post, created_at: 2.days.ago)
        post2 = create(:pending_post, created_at: 1.day.ago)
        create(:post_disapproval, post: post1, created_at: 2.hours.ago)
        create(:post_disapproval, post: post2, created_at: 1.hour.ago)

        get posts_path(tags: "disapproval_count:>0 width:>0 order:modqueue")
        assert_response :success
        assert_equal([post2, post1].map { it.id.to_s }, css_select(".post-preview").pluck("data-id"))

        get posts_path(tags: "disapproval_count:>0 width:>0 order:modqueue_asc")
        assert_response :success
        assert_equal([post1, post2].map { it.id.to_s }, css_select(".post-preview").pluck("data-id"))

        get posts_path(tags: "disapproval_count:>0 width:>0 order:disapproved")
        assert_response :success
        assert_equal([post2, post1].map { it.id.to_s }, css_select(".post-preview").pluck("data-id"))

        get posts_path(tags: "disapproval_count:>0 width:>0 order:disapproved_asc")
        assert_response :success
        assert_equal([post1, post2].map { it.id.to_s }, css_select(".post-preview").pluck("data-id"))
      end

      should "only link to a tag's forum discussions when the forum is enabled" do
        get posts_path(tags: "aaaa")
        assert_select "#related-list a[href=?]", forum_posts_path(search: { linked_to: "aaaa" }), text: "Discussions"

        Danbooru.config.stubs(:forum_enabled?).returns(false)
        get posts_path(tags: "aaaa")
        assert_response :success
        assert_select "#related-list a", text: "Discussions", count: 0
      end

      should "mark pages with explicit posts as adult" do
        create(:post, tag_string: "bbbb", rating: "e")

        get posts_path(tags: "aaaa")
        assert_select "meta[name=rating]", count: 0

        get posts_path(tags: "bbbb")
        assert_response :success
        assert_select "meta[name=rating][content=adult]"
      end

      context "the deleted sidebar link" do
        should "append status:deleted to searches without a deleted metatag" do
          get posts_path
          assert_response :success
          assert_select "#related-list a[href=?]", posts_path(tags: "status:deleted"), text: "Deleted"

          get posts_path(tags: "aaaa")
          assert_response :success
          assert_select "#related-list a[href=?]", posts_path(tags: "aaaa status:deleted"), text: "Deleted"
        end

        should "not be shown when the search already includes status:deleted or is:deleted" do
          get posts_path(tags: "status:deleted")
          assert_response :success
          assert_select "#related-list a", text: "Deleted", count: 0

          get posts_path(tags: "aaaa is:deleted")
          assert_response :success
          assert_select "#related-list a", text: "Deleted", count: 0

          get posts_path(tags: "aaaa -status:deleted")
          assert_response :success
          assert_select "#related-list a", text: "Deleted", count: 0
        end
      end

      context "the limit param" do
        setup do
          @user = create(:user, per_page: 2)
        end

        should "use the user's per page setting for a blank limit param" do
          get_auth posts_path(limit: ""), @user

          assert_response :success
          assert_select ".post-preview", count: 2
        end

        should "use the limit param" do
          get_auth posts_path(limit: 1), @user

          assert_response :success
          assert_select ".post-preview", count: 1
        end
      end

      context "thumbnail settings" do
        should "use the default size and hide votes by default" do
          get posts_path

          assert_response :success
          assert_select ".post-preview-180"
          assert_select ".post-preview-score", count: 0
          assert_select "a.post-preview-show-votes"
        end

        should "use the size and show_votes URL params" do
          get posts_path(size: 225, show_votes: true)

          assert_response :success
          assert_select ".post-preview-225"
          assert_select ".post-preview-score"
          assert_select "a.post-preview-hide-votes"
        end

        should "only keep the page and tags params in the vote login links for anonymous users" do
          get posts_path(tags: "order:id", page: 1, show_votes: true, size: 225)

          assert_response :success
          assert_select "a.post-upvote-link[href=?]", login_path(url: posts_path(page: 1, tags: "order:id")), count: Post.count
        end

        should "leave long searches out of the vote login links for anonymous users" do
          tags = "id:#{([Post.last.id] + ([0] * 200)).join(",")}"
          get posts_path(tags: tags, page: 1, show_votes: true)

          assert_response :success
          assert_select "a.post-upvote-link[href=?]", login_path(url: posts_path(page: 1)), count: 1
        end

        should "include the search in the thumbnail links" do
          get posts_path(tags: "order:id")

          assert_response :success
          assert_select "a.post-preview-link[href=?]", post_path(Post.last, q: "order:id")
        end

        should "leave long searches out of the thumbnail links" do
          tags = "id:#{([Post.last.id] + ([0] * 500)).join(",")}"
          get posts_path(tags: tags)

          assert_response :success
          assert_select "a.post-preview-link[href=?]", post_path(Post.last), count: 1
        end

        should "list the enabled beta features on the body" do
          stub_const(BetaFeature, :FEATURES, [BetaFeature.new(name: "test_feature", label: "Test feature", description: "A feature for testing.", released_to: "production")]) do
            cookies[:beta_feature_test_feature] = "true"
            get posts_path

            assert_response :success
            assert_select "body[data-beta-features='test_feature']"
          end
        end

        should "not list beta features that aren't enabled" do
          stub_const(BetaFeature, :FEATURES, [BetaFeature.new(name: "test_feature", label: "Test feature", description: "A feature for testing.", released_to: "production")]) do
            cookies[:beta_feature_test_feature] = "false"
            cookies[:beta_feature_nonexistent_feature] = "true"
            get posts_path

            assert_response :success
            assert_select "body[data-beta-features='']"
          end
        end

        should "enable beta features by default on betabooru" do
          BetaFeature.stubs(:release_stage).returns("betabooru")
          stub_const(BetaFeature, :FEATURES, [BetaFeature.new(name: "test_feature", label: "Test feature", description: "A feature for testing.", released_to: "betabooru")]) do
            get posts_path

            assert_response :success
            assert_select "body[data-beta-features='test_feature']"
          end
        end

        should "not enable beta features that aren't released to this site, even with the cookie" do
          BetaFeature.stubs(:release_stage).returns("production")
          stub_const(BetaFeature, :FEATURES, [BetaFeature.new(name: "test_feature", label: "Test feature", description: "A feature for testing.", released_to: "testbooru")]) do
            cookies[:beta_feature_test_feature] = "true"
            get posts_path

            assert_response :success
            assert_select "body[data-beta-features='']"
          end
        end

        should "delete the cookies of beta features that don't exist on this site" do
          BetaFeature.stubs(:release_stage).returns("production")
          features = [
            BetaFeature.new(name: "test_feature", label: "Test feature", description: "A feature for testing.", released_to: "production"),
            BetaFeature.new(name: "testbooru_feature", label: "Testbooru feature", description: "A feature for testing.", released_to: "testbooru"),
          ]
          stub_const(BetaFeature, :FEATURES, features) do
            cookies[:beta_feature_test_feature] = "false"
            cookies[:beta_feature_testbooru_feature] = "true"
            cookies[:beta_feature_removed_feature] = "true"
            cookies[:post_preview_size] = "225"
            get posts_path

            assert_response :success
            assert_equal("false", cookies[:beta_feature_test_feature])
            assert_equal("", cookies[:beta_feature_testbooru_feature].to_s)
            assert_equal("", cookies[:beta_feature_removed_feature].to_s)
            assert_equal("225", cookies[:post_preview_size])
          end
        end

        should "ignore beta feature cookies with names we can't have set" do
          get posts_path, headers: { "Cookie" => "beta_feature_x y=true; beta_feature_X=true; beta_feature_=true" }

          assert_response :success
          assert_no_match(/beta_feature/, response.headers["Set-Cookie"].to_s)
        end

        should "not crash when a beta feature cookie has an invalid UTF-8 value" do
          stub_const(BetaFeature, :FEATURES, [BetaFeature.new(name: "test_feature", label: "Test feature", description: "A feature for testing.", released_to: "production")]) do
            get posts_path, headers: { "Cookie" => "beta_feature_test_feature=%FF" }

            assert_response :success
            assert_select "body[data-beta-features='']"
          end
        end

        should "not send any cookies when there aren't any stale beta feature cookies" do
          stub_const(BetaFeature, :FEATURES, [BetaFeature.new(name: "test_feature", label: "Test feature", description: "A feature for testing.", released_to: "production")]) do
            cookies[:beta_feature_test_feature] = "true"
            get posts_path

            assert_response :success
            assert_no_match(/beta_feature/, response.headers["Set-Cookie"].to_s)
          end
        end

        should "use the size and show_votes cookies" do
          cookies[:post_preview_size] = "225"
          cookies[:post_preview_show_votes] = "true"
          get posts_path

          assert_response :success
          assert_select ".post-preview-225"
          assert_select ".post-preview-score"
          assert_select "a.post-preview-hide-votes"
        end

        should "prefer the URL params over the cookies" do
          cookies[:post_preview_size] = "225"
          cookies[:post_preview_show_votes] = "true"
          get posts_path(size: 150, show_votes: false)

          assert_response :success
          assert_select ".post-preview-150"
          assert_select ".post-preview-score", count: 0
        end

        should "return 400 for tags params that aren't strings" do
          get posts_path, params: { tags: ["search:all"] }
          assert_response 400

          get posts_path(format: :json), params: { tags: { a: "search:all" }}
          assert_response 400

          post posts_path(format: :json), params: { tags: 2023 }, as: :json, headers: { "X-HTTP-Method-Override" => "GET" }
          assert_response 400

          post posts_path(format: :json), params: { tags: false }, as: :json, headers: { "X-HTTP-Method-Override" => "GET" }
          assert_response 400
        end

        should "return 400 for post params that aren't a hash" do
          get posts_path, params: { post: ["touhou"] }
          assert_response 400
        end

        should "ignore array and hash size, show_votes, and save_data params" do
          cookies[:post_preview_size] = "225"
          cookies[:post_preview_show_votes] = "true"

          get posts_path, params: { size: ["150"], show_votes: ["false"], save_data: ["false"] }, headers: { "Save-Data" => "on" }
          assert_response :success
          assert_select ".post-preview-225"
          assert_select ".post-preview-score"
          assert_select "body[data-current-user-save-data=?]", "true"

          get posts_path, params: { size: { a: "150" }, show_votes: { a: "false" }, save_data: { a: "false" }}, headers: { "Save-Data" => "on" }
          assert_response :success
          assert_select ".post-preview-225"
          assert_select ".post-preview-score"
          assert_select "body[data-current-user-save-data=?]", "true"
        end

        should "keep the search and page number in the thumbnail size menu" do
          get posts_path(tags: "1girl", page: 2, size: 225)

          assert_response :success
          small = URI.parse(css_select(".preview-size-menu a").find { |link| link.text == "Small" }["href"])
          assert_equal("/posts", small.path)
          assert_equal({ "tags" => "1girl", "page" => "2", "size" => "150" }, Rack::Utils.parse_query(small.query))
          assert_select ".preview-size-menu a.font-bold", text: "Large", count: 1
        end
      end

      context "when using sequential pagination" do
        should "work with page=a0" do
          get posts_path(page: "a0")
          assert_response :success
          assert_select ".post-preview", count: 3
          assert_select "a.paginator-prev", count: 0
          assert_select "a.paginator-next", count: 1
        end

        should "work with page=b0" do
          get posts_path(page: "b0")
          assert_response :success
          assert_select ".post-preview", count: 0
          assert_select "a.paginator-prev", count: 0
          assert_select "a.paginator-next", count: 0
        end

        should "work with page=b100000" do
          get posts_path(page: "b100000")
          assert_response :success
          assert_select ".post-preview", count: 3
          assert_select "a.paginator-prev", count: 1
          assert_select "a.paginator-next", count: 0
        end

        should "go through every post of a sorted search once with page=b<id>" do
          user = create(:gold_user)
          post1 = create(:post, tag_string: "aaa", score: 5)
          post2 = create(:post, tag_string: "aaa", score: 1)
          post3 = create(:post, tag_string: "bbb", score: 9)
          post4 = create(:post, tag_string: "aaa", score: 3)
          create(:favorite, post: post4, user: user)
          create(:favorite, post: post1, user: user)
          create(:favorite, post: post2, user: user)
          as(create(:user)) { create(:pool, name: "Foo", post_ids: [post2.id, post4.id, post1.id]) }

          assert_equal([post2.id, post1.id, post4.id], search_ids("ordfav:#{user.name}", user: user))
          assert_equal([post4.id, post2.id], search_ids("ordfav:#{user.name}", user: user, limit: 2, page: "b#{post4.id + 1}"))
          assert_equal([post1.id], search_ids("ordfav:#{user.name}", user: user, limit: 2, page: "b#{post2.id}"))

          assert_equal([post4.id, post2.id], search_ids("ordpool:foo", user: user, limit: 2, page: "b#{post4.id + 1}"))
          assert_equal([post1.id], search_ids("ordpool:foo", user: user, limit: 2, page: "b#{post2.id}"))

          assert_equal([post4.id, post2.id], search_ids("aaa order:score", user: user, limit: 2, page: "b#{post4.id + 1}"))
          assert_equal([post1.id], search_ids("aaa order:score", user: user, limit: 2, page: "b#{post2.id}"))
        end

        should "work with page=a100000" do
          get posts_path(page: "a100000")
          assert_response :success
          assert_select ".post-preview", count: 0
          assert_select "a.paginator-prev", count: 0
          assert_select "a.paginator-next", count: 0
        end

        should "accept post IDs too large for the ID column" do
          get posts_path(page: "b99999999999999999999"), as: :json
          assert_response :success
          assert_equal(Post.order(id: :desc).ids, response.parsed_body.pluck("id"))

          get posts_path(page: "a99999999999999999999"), as: :json
          assert_response :success
          assert_equal([], response.parsed_body)
        end
      end

      context "the save search button" do
        should "save a new search for a search the user hasn't saved" do
          get_auth posts_path(tags: "aaaa"), @user

          assert_response :success
          assert_select "#save-search:not([data-edit-url])", text: "Save search"
        end

        should "edit the existing search for a search the user has already saved" do
          @saved_search = create(:saved_search, user: @user, query: "aaaa", label_string: "artist")
          get_auth posts_path(tags: " AAAA "), @user

          assert_response :success
          assert_select "#save-search[data-edit-url='/saved_searches/#{@saved_search.id}/edit']", text: "Edit saved search"
        end

        should "not edit another user's search" do
          create(:saved_search, user: create(:user), query: "aaaa", label_string: "artist")
          get_auth posts_path(tags: "aaaa"), @user

          assert_response :success
          assert_select "#save-search:not([data-edit-url])", text: "Save search"
        end

        should "not be shown to anonymous users" do
          get posts_path(tags: "aaaa")

          assert_response :success
          assert_select "#save-search", count: 0
        end
      end

      context "for an empty search" do
        should "render the first page" do
          get root_path
          assert_response :success
          assert_seo_canonical_url_equals(root_url)

          get posts_path
          assert_response :success
          assert_seo_canonical_url_equals(root_url)

          get posts_path(page: 1)
          assert_response :success
          assert_seo_canonical_url_equals(root_url)
        end

        should "render the second page" do
          get posts_path(page: 2, limit: 1)
          assert_response :success
          assert_seo_canonical_url_equals(posts_url(page: 2, limit: 1))
        end
      end

      context "with a single tag search" do
        should "render for an empty tag" do
          get posts_path, params: { tags: "does_not_exist" }
          assert_response :success
          assert_select "#show-excerpt-link", count: 0
          assert_seo_canonical_url_equals(posts_url(tags: "does_not_exist"))
        end

        should "render for an artist tag" do
          create(:artist, name: "bkub")
          get posts_path, params: { tags: "bkub" }

          assert_response :success
          assert_select "#show-excerpt-link", count: 1, text: "Artist"
        end

        should "show the tag's wiki, with an edit shortcut for users who can edit it" do
          wiki = as(@user) { create(:wiki_page, title: "aaaa", body: "about aaaa", other_names: ["ああ"]) }

          get posts_path(tags: "aaaa")
          assert_response :success
          assert_select "#excerpt .prose", text: /about aaaa/
          assert_select "#excerpt .wiki-other-name", text: "ああ"
          assert_select "#excerpt a[data-shortcut=e]", count: 0

          get_auth posts_path(tags: "aaaa"), @user
          assert_select "#excerpt a[data-shortcut=e][href=?]", edit_wiki_page_path(wiki.id)
        end

        should "say when the tag is deprecated" do
          Tag.find_by_name("aaaa").update!(is_deprecated: true, updater: @user)

          get posts_path(tags: "aaaa")
          assert_response :success
          assert_select "#excerpt .fineprint", count: 1, text: /This tag is deprecated and can't be added to new posts/

          as(@user) { create(:wiki_page, title: "aaaa") }
          get posts_path(tags: "aaaa")
          assert_response :success
          assert_select "#excerpt .prose .fineprint", count: 1, text: /This tag is deprecated and can't be added to new posts/
        end

        should "only let search engines index searches for a single tag" do
          create(:post, tag_string: "aaa bbb")

          get posts_path(tags: "aaa")
          assert_select "meta[name=robots][content=noindex]", count: 0

          get posts_path(tags: "aaa bbb")
          assert_select "meta[name=robots][content=noindex]"
        end

        should "treat `~tag` and `(tag)` the same as `tag` for search engines" do
          create(:post, tag_string: "aaa bbb")

          get posts_path(tags: "aaa")
          assert_select "meta[name=robots][content=noindex]", count: 0
          assert_select "meta[name=description][content^=?]", "See 1 Aaa images on"

          get posts_path(tags: "~aaa")
          assert_select "meta[name=robots][content=noindex]", count: 0
          assert_select "meta[name=description][content^=?]", "See 1 Aaa images on"

          get posts_path(tags: "(aaa)")
          assert_select "meta[name=robots][content=noindex]", count: 0
          assert_select "meta[name=description][content^=?]", "See 1 Aaa images on"
        end

        should "show the same sidebar tags for `~tag` and `(tag)` as for `tag`" do
          create(:artist_tag, name: "some_artist")
          create(:post, tag_string: "foo bar some_artist")
          Tag.find_by_name("foo").update!(is_deprecated: true, updater: @user)

          get posts_path(tags: "foo")
          assert_equal(["bar", "foo"], css_select("#tag-box li").pluck("data-tag-name").sort)

          get posts_path(tags: "~foo")
          assert_equal(["bar", "foo"], css_select("#tag-box li").pluck("data-tag-name").sort)

          get posts_path(tags: "(foo)")
          assert_equal(["bar", "foo"], css_select("#tag-box li").pluck("data-tag-name").sort)
        end

        should "use the best post the user can see as the preview image" do
          create(:post, tag_string: "aaa", rating: "s", score: 1)
          best_post = create(:post, tag_string: "aaa", rating: "s", score: 2)
          create(:post, tag_string: "aaa", rating: "s", score: 0)
          create(:post, tag_string: "aaa", rating: "e", score: 3)
          create(:deleted_post, tag_string: "aaa", rating: "s", score: 4)
          create(:post, tag_string: "aaa", rating: "s", score: 5, is_banned: true)

          get posts_path(tags: "aaa status:any")
          assert_select "meta[property='og:image'][content=?]", best_post.media_asset.variant(:original).file_url
        end

        should "not let search engines index pages past 50" do
          get posts_path(tags: "aaa", page: 50)
          assert_response :success
          assert_select "meta[name=robots][content=noindex]", count: 0

          get posts_path(tags: "aaa", page: 51)
          assert_response :success
          assert_select "meta[name=robots][content=noindex]"
        end

        should "render for a banned artist tag" do
          artist = create(:artist, is_banned: true)
          create(:post, tag_string: artist.name)
          get posts_path, params: { tags: artist.name }

          assert_response 451
        end

        should "only show posts for a banned artist tag to approvers" do
          artist = create(:artist, is_banned: true)
          create(:post, tag_string: artist.name)

          get_auth posts_path(tags: artist.name), create(:user)
          assert_response 451

          get_auth posts_path(tags: artist.name), create(:approver)
          assert_response :success
        end

        should "not show the takedown artist notice for a non-artist search where all posts are banned" do
          artist = create(:artist, is_banned: true)
          create(:post, tag_string: "#{artist.name} character_a")

          get posts_path, params: { tags: "character_a" }

          assert_response :success
          assert_select "#show-excerpt-link", text: "Artist", count: 0
          assert_select ".hidden-posts-notice", text: /takedown request/, count: 0
        end

        should "show the takedown notice for an artist search where all posts are banned" do
          create(:artist, name: "bkub")
          as(@user) { create(:post, tag_string: "bkub", is_banned: true) }

          get posts_path, params: { tags: "bkub" }

          assert_response :success
          assert_select ".hidden-posts-notice", text: /takedown request/, count: 1
        end

        should "not show the takedown notice for an artist search where only some posts are banned" do
          create(:artist, name: "bkub")
          create(:post, tag_string: "bkub")
          create(:post, tag_string: "bkub", is_banned: true)

          get posts_path, params: { tags: "bkub" }

          assert_response :success
          assert_select ".hidden-posts-notice", count: 1
          assert_select ".hidden-posts-notice", text: /takedown request/, count: 0
        end

        should "render for a tag with a wiki page" do
          as(@user) { create(:post, tag_string: "char:fumimi", rating: "s") }
          get posts_path, params: { tags: "fumimi" }
          assert_response :success
          assert_select "#show-excerpt-link", count: 1, text: "Wiki"

          @wiki = as(@user) { create(:wiki_page, title: "fumimi") }
          get posts_path, params: { tags: "fumimi" }
          assert_response :success
          assert_select "#show-excerpt-link", count: 1, text: "Wiki"

          as(@user) { @wiki.update(is_deleted: true) }
          get posts_path, params: { tags: "bkub" }
          assert_response :success
          assert_select "#show-excerpt-link", count: 0
        end

        should "render for an aliased tag" do
          create(:tag_alias, antecedent_name: "lav", consequent_name: "looking_at_viewer")
          as(@user) { create(:wiki_page, title: "looking_at_viewer") }
          @post = create(:post, tag_string: "looking_at_viewer", rating: "s")

          get posts_path, params: { tags: "lav" }
          assert_response :success
          assert_select "#post_#{@post.id}", count: 1
          assert_select "#excerpt .wiki-link[href='/wiki_pages/looking_at_viewer']", count: 1
        end

        should "render for a wildcard tag search" do
          create(:post, tag_string: "1girl solo")
          get posts_path(tags: "*girl*")
          assert_response :success
          assert_select "#show-excerpt-link", count: 0
        end

        should "render for a search:all search" do
          create(:saved_search, user: @user)
          get posts_path(tags: "search:all")

          assert_response :success
          assert_select "input[name=tags][value='search:all']"
        end

        should "return no posts for a search:all search when Redis is down" do
          create(:saved_search, user: @user, query: "aaa")
          create(:post, tag_string: "aaa")
          SavedSearch.stubs(:redis).returns(Redis.new(url: "redis://127.0.0.1:1"))
          get_auth posts_path(tags: "search:all"), @user

          assert_response :success
          assert_select ".post-preview", count: 0
        end

        should "link to the next page of a search:all search" do
          create_list(:post, 2, tag_string: "aaa")
          create(:saved_search, query: "aaa", user: @user)

          SavedSearch.stubs(:redis).returns(MockRedis.new)
          SavedSearch.populate("aaa")
          get_auth posts_path(tags: "search:all", limit: 1), @user

          assert_select ".post-preview", count: 1
          assert_select "a.paginator-next", count: 1
        end

        should "show the wiki excerpt for a wiki page without a tag" do
          as(@user) { create(:wiki_page, title: "no_tag", body: "hello there") }
          get posts_path(tags: "no_tag")
          assert_select "#show-excerpt-link", count: 1
          assert_select "#excerpt", count: 1
          assert_select "#excerpt .prose", text: /hello there/
        end

        should "show a notice for a single tag search with a pending BUR" do
          create(:post, tag_string: "foo")
          create(:bulk_update_request, script: "create alias foo -> bar")
          get_auth posts_path(tags: "foo"), @user
          assert_select ".tag-change-notice"
        end

        should "show a notice for a single tag search with multiple pending BURs in multiple topics" do
          topic1 = create(:forum_topic)
          topic2 = create(:forum_topic)
          create(:post, tag_string: "foo")
          create(:bulk_update_request, script: "create alias foo -> bar", forum_topic: topic1)
          create(:bulk_update_request, script: "create alias foo -> baz", forum_topic: topic1)
          create(:bulk_update_request, script: "create alias foo -> qux", forum_topic: topic2)
          create(:bulk_update_request, script: "create alias foo -> blah", forum_topic: topic2)

          get_auth posts_path(tags: "foo"), @user
          assert_select ".tag-change-notice"
        end

        should "show the wiki's links and excerpt in the wiki excerpt and the meta description" do
          create(:tag, name: "hat", category: Tag.categories.general, post_count: 1)
          as(@user) { create(:wiki_page, title: "1girl", body: "A [[hat]] and a [[nonexistent tag]].\n\nSecond paragraph.") }
          create(:post, tag_string: "1girl")
          get posts_path, params: { tags: "1girl" }

          assert_response :success
          assert_select "#excerpt a.dtext-wiki-link.tag-type-#{Tag.categories.general}", text: "hat"
          assert_select "#excerpt a.dtext-wiki-link.dtext-wiki-does-not-exist.dtext-tag-does-not-exist", text: "nonexistent tag"
          assert_select "meta[name=description][content=?]", "See 1 1Girl images on #{Danbooru.config.app_name}. A hat and a nonexistent tag."
        end

        should "say about how many images the tag has in the meta description" do
          create(:tag, name: "touhou", post_count: 1_920)

          get posts_path(tags: "touhou")
          assert_response :success
          assert_match(/\ASee over 1\.9 thousand touhou images/i, css_select("meta[name=description]").first["content"])
        end

        should "show deleted posts for a status:DELETED search" do
          create(:deleted_post)
          get_auth posts_path(tags: "status:DELETED"), @user
          assert_select ".post-preview.post-status-deleted", count: 1
        end

        should "show the wiki tab for a negated tag" do
          create(:post, tag_string: "touhou")
          as(create(:user)) { create(:wiki_page, title: "touhou") }

          get posts_path(tags: "-touhou")
          assert_response :success
          assert_select "#show-excerpt-link", count: 1, text: "Wiki"
        end
      end

      context "with a multi-tag search" do
        should "render" do
          as(create(:user)) do
            create(:post, tag_string: "1girl solo", rating: "s")
            create(:wiki_page, title: "1girl")
          end

          get posts_path, params: { tags: "1girl solo" }
          assert_response :success
          assert_select "#show-excerpt-link", count: 0
        end

        should "work when the same metatag is both quoted and unquoted" do
          post = create(:post, rating: "g")

          get posts_path, params: { tags: 'rating:g rating:"g"' }

          assert_response :success
          assert_select "#post_#{post.id}", 1
        end

        should "show the takedown notice for a search that includes a banned artist tag" do
          artist = create(:artist, is_banned: true)
          create(:post, tag_string: "#{artist.name} 1girl")

          get posts_path, params: { tags: "#{artist.name} 1girl" }

          assert_response :success
          assert_select ".hidden-posts-notice", text: /takedown request/, count: 1
        end

        should "not show the takedown notice when the artist tag in the search is negated" do
          create(:artist, name: "bkub", is_banned: true)
          create(:post, tag_string: "1girl", is_banned: true)

          get posts_path, params: { tags: "-bkub 1girl" }

          assert_response :success
          assert_select ".hidden-posts-notice", text: /takedown request/, count: 0
        end

        should "show the wiki excerpt if the search has a tag with a wiki" do
          as(@user) { create(:wiki_page, title: "1girl") }
          create(:post, tag_string: "1girl rating:s")
          get posts_path, params: { tags: "1girl rating:s" }

          assert_response :success
          assert_select "a.wiki-excerpt-link", count: 1
        end

        should "show the blank wiki excerpt if the search has tag without a wiki" do
          create(:post, tag_string: "1girl rating:s")
          get posts_path, params: { tags: "1girl rating:s" }

          assert_response :success
          assert_select "a.blank-wiki-excerpt-link", count: 1
        end

        should "link to the deleted wiki page instead of creating a new one if the tag's wiki page was deleted" do
          wiki_page = as(@user) { create(:wiki_page, title: "1girl", is_deleted: true) }
          create(:post, tag_string: "1girl rating:s")
          get posts_path, params: { tags: "1girl rating:s" }

          assert_response :success
          assert_select "#excerpt", text: /The wiki page for the tag 1girl was deleted/
          assert_select "#excerpt a[href=?]", wiki_page_path(wiki_page), text: "View deleted wiki page"
          assert_select "a[href^=?]", new_wiki_page_path, count: 0
        end

        should "render an error when searching for too many tags" do
          get posts_path, params: { tags: "1 2 3 4" }

          assert_response 422
          assert_select "h1", "Search Error"
        end

        should "not count the upvotes: metatag against the tag limit" do
          get posts_path, params: { tags: "1girl solo upvotes:>5" }

          assert_response :success
        end

        should "count the upvote: metatag against the tag limit" do
          get posts_path, params: { tags: "1girl solo upvote:#{@user.name}" }

          assert_response 422
          assert_select "h1", "Search Error"
        end

        should "count status:, is:, parent:, and child: searches that use subqueries against the tag limit" do
          get posts_path, params: { tags: "1girl solo status:appealed" }
          assert_response 422

          get posts_path, params: { tags: "1girl solo -status:MODQUEUE" }
          assert_response 422

          get posts_path, params: { tags: "1girl solo is:unmoderated" }
          assert_response 422

          get posts_path, params: { tags: "1girl solo is:wiki_image" }
          assert_response 422

          get posts_path, params: { tags: "1girl solo parent:deleted" }
          assert_response 422

          get posts_path, params: { tags: "1girl solo child:modqueue" }
          assert_response 422

          get posts_path, params: { tags: "1girl parent:deleted parent:deleted" }
          assert_response 422
        end

        should "not count other status:, is:, parent:, and child: searches against the tag limit" do
          get posts_path, params: { tags: "1girl solo status:deleted is:sfw parent:none child:any" }
          assert_response :success

          get posts_path, params: { tags: "1girl solo status:pending is:parent parent:#{@post.id}" }
          assert_response :success
        end

        should "not count filesize:, width:, height:, and limit: for logged-out users" do
          post = create(:post, tag_string: "aaa bbb")
          get posts_path(format: :json, tags: "aaa bbb filesize:<100mb width:<10000 height:<10000 limit:20")
          assert_response :success
          assert_equal([post.id], response.parsed_body.pluck("id"))

          get posts_path(format: :json, tags: "aaa bbb ccc")
          assert_response 422
        end

        should "render an error for a random: metatag that isn't a number" do
          get posts_path(format: :json), params: { tags: "random:abc" }

          assert_response 422
          assert_equal("'random:abc' must be a number", response.parsed_body["message"])
        end

        should "render an error for a metatag with too many items" do
          ids = (1..(Searchable::ValueParser::MAX_ITEMS + 1)).to_a.join(",")
          get posts_path(format: :json), params: { tags: "-id:#{ids}" }

          assert_response 422
          assert_equal("Can't search for more than 1000 items in a list", response.parsed_body["message"])
        end

        should "render an error for a metatag with an invalid value" do
          get posts_path, params: { tags: "-score:foo" }
          assert_response 422

          get posts_path(format: :json), params: { tags: "-date:2021-13-01" }
          assert_response 422
          assert_equal("'2021-13-01' is not a valid date", response.parsed_body["message"])
        end

        should "tell anonymous users to sign up when searching for too many tags" do
          get posts_path, params: { tags: "1 2 3" }

          assert_response 422
          assert_select "#page a[href=?]", new_user_path, text: "Sign up"
          assert_select "#page a[href=?]", new_user_upgrade_path, count: 0
        end

        should "tell members to upgrade when searching for too many tags" do
          get_auth posts_path, create(:user), params: { tags: "1 2 3 4" }

          assert_response 422
          assert_select "#page a[href=?]", new_user_upgrade_path, text: "Upgrade your account"
          assert_select "#page a[href=?]", new_user_path, count: 0
        end

        should "render an error when exceeding the page limit" do
          get posts_path, params: { page: 1001 }

          assert_response 410
          assert_select "h1", "Search Error"
        end

        should "render if the search count times out" do
          PostQuery.any_instance.stubs(:exact_count).returns(nil)
          get posts_path, params: { tags: "1girl", safe_mode: "true" }

          assert_response :success
        end

        should "link to the deleted artist entry when searching for the artist with a metatag" do
          artist = create(:artist, name: "bkub", is_deleted: true)
          create(:post, tag_string: "bkub", rating: "s")

          get posts_path(tags: "bkub rating:s")
          assert_response :success
          assert_select "#excerpt a[href='#{artist_path(artist)}']", text: "View deleted artist entry"
        end
      end

      context "with an invalid search" do
        should "return an error for an ID with an underscore" do
          create(:post)

          get posts_path(format: :json, tags: "id:1_0")
          assert_response 422
          assert_match(/'1_0' is not a valid integer/, response.parsed_body["message"])

          get pools_path(format: :json, search: { id: "1_2" })
          assert_response 422

          get users_path(format: :json, search: { level: "2_0" })
          assert_response 422
        end

        should "find no posts when mpixels: or duration: is too large for a float" do
          create(:post)

          get posts_path(tags: "mpixels:1e400"), as: :json
          assert_response :success
          assert_equal([], response.parsed_body)

          get posts_path(tags: "duration:#{"9" * 400}"), as: :json
          assert_response :success
          assert_equal([], response.parsed_body)
        end

        should "find no posts for an ai: search without a tag name" do
          get posts_path(tags: "ai:"), as: :json
          assert_response :success
          assert_equal([], response.parsed_body)

          get posts_path(tags: "ai:,"), as: :json
          assert_response :success
          assert_equal([], response.parsed_body)

          get posts_path(tags: "ai:,50"), as: :json
          assert_response :success
          assert_equal([], response.parsed_body)
        end
      end

      context "with a pool: search" do
        setup do
          CurrentUser.user = create(:user)
        end

        teardown do
          CurrentUser.user = nil
        end

        should "render for a pool: search" do
          pool1 = create(:pool)
          pool2 = create(:pool)
          create(:post, tag_string: "solo pool:#{pool1.id}", rating: "s")
          create(:wiki_page, title: "solo")

          get posts_path(tags: "pool:#{pool1.id}")
          assert_response :success
          assert_select "#show-excerpt-link", count: 1, text: "Pool"

          get posts_path(tags: "pool:#{pool1.id} rating:s")
          assert_response :success
          assert_select "#show-excerpt-link", count: 1, text: "Pool"

          get posts_path(tags: "pool:#{pool1.id} solo")
          assert_response :success
          assert_select "#show-excerpt-link", count: 1, text: "Wiki"

          get posts_path(tags: "pool:#{pool1.id} -pool:#{pool2.id}")
          assert_response :success
          assert_select "#show-excerpt-link", count: 0
        end

        should "not find a pool or favgroup when the ID has extra characters after it" do
          pool = as(@user) { create(:pool, post_ids: [@post.id]) }
          favgroup = create(:favorite_group, creator: @user, post_ids: [@post.id])

          get_auth posts_path(format: :json, tags: "pool:#{pool.id}abc"), @user
          assert_response :success
          assert_equal([], response.parsed_body)

          get_auth posts_path(format: :json, tags: "favgroup:#{favgroup.id}abc"), @user
          assert_response :success
          assert_equal([], response.parsed_body)
        end

        should "show the pool, with an edit shortcut for users who can edit it" do
          pool = create(:pool, name: "cool pool", description: "about the pool")

          get posts_path(tags: "pool:#{pool.id}")
          assert_response :success
          assert_select "#excerpt h2", text: /Series:\s+cool pool/
          assert_select "#excerpt #description", text: /about the pool/
          assert_select "#excerpt .inactive", count: 0
          assert_select "#excerpt a[data-shortcut=e]", count: 0

          pool.update!(is_deleted: true)
          get_auth posts_path(tags: "pool:#{pool.id}"), @user
          assert_response :success
          assert_select "#excerpt h2 .inactive", text: "(deleted)"
          assert_select "#excerpt a[data-shortcut=e][href=?]", edit_pool_path(pool)
        end

        should "find and edit pools with Unicode names however the name is typed" do
          post1 = create(:post)
          post2 = create(:post)
          kanji = as(@user) { create(:pool, name: "山田_太郎", post_ids: [post1.id]) }
          accent = as(@user) { create(:pool, name: "\u00E9tude", post_ids: [post1.id]) }
          emoji = as(@user) { create(:pool, name: "family_👨‍👩‍👧", post_ids: [post1.id]) }

          get posts_path(format: :json, tags: "pool:\"山田\u3000太郎\"")
          assert_equal([post1.id], response.parsed_body.pluck("id"))
          get posts_path(format: :json, tags: "pool:e\u0301tude")
          assert_equal([post1.id], response.parsed_body.pluck("id"))
          get posts_path(format: :json, tags: "pool:family_👨‍👩‍👧")
          assert_equal([post1.id], response.parsed_body.pluck("id"))

          put_auth post_path(post2), @user, params: { post: { tag_string: "tagme pool:\"山田\u3000太郎\" pool:e\u0301tude pool:family_👨‍👩‍👧" }}, as: :json
          assert_response :success
          assert_equal([post1.id, post2.id], kanji.reload.post_ids)
          assert_equal([post1.id, post2.id], accent.reload.post_ids)
          assert_equal([post1.id, post2.id], emoji.reload.post_ids)
        end
      end

      context "with a favgroup: search" do
        setup do
          CurrentUser.user = create(:user)
        end

        teardown do
          CurrentUser.user = nil
        end

        should "render for a favgroup: search" do
          wiki = create(:wiki_page, title: "solo")
          post1 = create(:post, tag_string: "solo", rating: "s")
          favgroup1 = create(:favorite_group, post_ids: [post1.id])
          favgroup2 = create(:favorite_group)

          get posts_path(tags: "favgroup:#{favgroup1.id}")
          assert_response :success
          assert_select "#show-excerpt-link", count: 1, text: "Favorite Group"

          get posts_path(tags: "favgroup:#{favgroup1.id} rating:s")
          assert_response :success
          assert_select "#show-excerpt-link", count: 1, text: "Favorite Group"

          get posts_path(tags: "favgroup:#{favgroup1.id} solo")
          assert_response :success
          assert_select "#show-excerpt-link", count: 1, text: "Wiki"

          get posts_path(tags: "favgroup:#{favgroup1.id} -favgroup:#{favgroup2.id}")
          assert_response :success
          assert_select "#show-excerpt-link", count: 0
        end

        should "show the favgroup, with an edit shortcut for its creator" do
          favgroup = create(:favorite_group, name: "cool group", creator: @user)

          get_auth posts_path(tags: "favgroup:#{favgroup.id}"), create(:user)
          assert_response :success
          assert_select "#excerpt a[href=?]", favorite_group_path(favgroup), text: "cool group"
          assert_select "#excerpt a[data-shortcut=e]", count: 0

          get_auth posts_path(tags: "favgroup:#{favgroup.id}"), @user
          assert_response :success
          assert_select "#excerpt a[data-shortcut=e][href=?]", edit_favorite_group_path(favgroup)
        end
      end

      context "with an md5 param" do
        should "render" do
          get posts_path, params: { md5: @post.md5 }
          assert_redirected_to(@post)
        end

        should "ignore case" do
          get posts_path, params: { md5: @post.md5.upcase }
          assert_redirected_to(@post)
        end

        should "return error on nonexistent md5" do
          get posts_path(md5: "foo")
          assert_response 404
        end
      end

      context "searching for the md5 of a post the user can't see" do
        setup do
          @hidden_post = create(:post, is_banned: true)
        end

        should "not allow range searches on the md5: and pixelhash: metatags by non-moderators" do
          %w[md5 pixelhash].each do |metatag|
            get posts_path(tags: "id:#{@hidden_post.id} #{metatag}:>=#{"0" * 32}"), as: :json
            assert_equal([], response.parsed_body.pluck("id"), metatag)

            get posts_path(tags: "id:#{@hidden_post.id} #{metatag}:#{"0" * 32}..#{"f" * 32}"), as: :json
            assert_equal([], response.parsed_body.pluck("id"), metatag)
          end
        end

        should "allow range searches on the md5: metatag by moderators" do
          get_auth posts_path(tags: "id:#{@hidden_post.id} md5:>=#{"0" * 32}"), create(:moderator_user), as: :json
          assert_equal([@hidden_post.id], response.parsed_body.pluck("id"))
        end

        should "use the policy's searchable attributes for the md5: and pixelhash: metatags" do
          PostPolicy.any_instance.stubs(:searchable_attributes).returns([:md5])
          MediaAssetPolicy.any_instance.stubs(:searchable_attributes).returns([:pixel_hash])

          %w[md5 pixelhash].each do |metatag|
            get posts_path(tags: "id:#{@hidden_post.id} #{metatag}:>=#{"0" * 32}"), as: :json
            assert_equal([@hidden_post.id], response.parsed_body.pluck("id"), metatag)
          end
        end

        should "allow exact searches on the md5: metatag by non-moderators" do
          get posts_path(tags: "id:#{@hidden_post.id} md5:#{@hidden_post.md5}"), as: :json
          assert_equal([@hidden_post.id], response.parsed_body.pluck("id"))
        end

        should "return an error for partial md5 searches through nested searches by non-moderators" do
          get users_path(search: { posts: { md5_like: "0*" }}), as: :json
          assert_response 422

          get users_path(search: { posts: { md5_not_regex: "^0" }}), as: :json
          assert_response 422

          get_auth users_path(search: { posts: { md5_like: "0*" }}), create(:user), as: :json
          assert_response 422
        end

        should "allow exact md5 searches through nested searches by non-moderators" do
          get users_path(search: { posts: { md5: @hidden_post.md5 }}), as: :json
          assert_equal([@hidden_post.uploader_id], response.parsed_body.pluck("id"))
        end

        should "allow partial md5 searches through nested searches by moderators" do
          get_auth users_path(search: { posts: { md5_like: "#{@hidden_post.md5.first(4)}*" }}), create(:moderator_user), as: :json
          assert_equal([@hidden_post.uploader_id], response.parsed_body.pluck("id"))
        end
      end

      context "with a random search" do
        should "render" do
          get posts_path, params: { tags: "order:random" }
          assert_response :success

          get posts_path(tags: "random:1")
          assert_response :success

          get posts_path(random: "1")
          assert_redirected_to posts_path(tags: "random:20", format: :html)

          get posts_path(random: "1"), as: :json
          assert_redirected_to posts_path(tags: "random:20", format: :json)

          get posts_path(tags: "touhou", random: "true")
          assert_redirected_to posts_path(tags: "touhou random:20", format: :html)
        end

        should "render with multiple posts" do
          @posts = create_list(:post, 2)

          get posts_path(random: "1")
          assert_redirected_to posts_path(tags: "random:20", format: :html)
        end

        should "return all posts for a .json response" do
          create_list(:post, 2, tag_string: "honk_honk")
          get posts_path, params: { tags: "honk_honk order:random" }, as: :json

          assert_response :success
          assert_equal(true, response.parsed_body.is_a?(Array))
          assert_equal(2, response.parsed_body.size)
        end

        should "work for the random param on an OR search" do
          # `random:` picks the posts closest to random MD5s, so spread them out to make sure that both are picked.
          post1 = create(:post, tag_string: "aaa", md5: "0" * 32)
          post2 = create(:post, tag_string: "bbb", md5: "8".ljust(32, "0"))
          user = create(:gold_user)

          get_auth posts_path(format: :json, tags: "aaa or bbb", random: "1"), user
          assert_redirected_to posts_path(format: :json, tags: "aaa or bbb random:20")

          follow_redirect!
          assert_response :success
          assert_equal([post1.id, post2.id], response.parsed_body.pluck("id").sort)
        end

        should "only return rating:g posts for the random param on an OR search in safe mode" do
          # `random:` picks the posts closest to random MD5s, so spread them out to make sure that both are picked.
          post1 = create(:post, tag_string: "aaa", rating: "g", md5: "0" * 32)
          post2 = create(:post, tag_string: "bbb", rating: "g", md5: "8".ljust(32, "0"))
          create(:post, tag_string: "aaa", rating: "e", md5: "4".ljust(32, "0"))

          get_auth posts_path(format: :json, tags: "aaa or bbb", random: "1", safe_mode: true), create(:gold_user)
          assert_redirected_to posts_path(format: :json, tags: "(aaa or bbb) rating:g random:20")

          follow_redirect!
          assert_response :success
          assert_equal([post1.id, post2.id], response.parsed_body.pluck("id").sort)
        end
      end

      context "with the .atom format" do
        should "render without tags" do
          get posts_path(format: :atom)

          assert_response :success
          assert_select "entry", 3
        end

        should "render with tags" do
          get posts_path(format: :atom), params: { tags: "aaaa" }

          assert_response :success
          assert_select "entry", 1
        end

        should "title entries with the post's characters, copyrights and artists" do
          create(:tag, name: "cirno", category: Tag.categories.character)
          create(:tag, name: "touhou", category: Tag.categories.copyright)
          create(:tag, name: "bkub", category: Tag.categories.artist)
          post = create(:post, tag_string: "cirno touhou bkub solo")
          get posts_path(format: :atom), params: { tags: "id:#{post.id}" }

          assert_response :success
          assert_select "entry title", text: "cirno (touhou) drawn by bkub"
        end

        should "include the post's rating in each entry" do
          post = create(:post, tag_string: "1girl solo", rating: "e")
          get posts_path(format: :atom), params: { tags: "id:#{post.id}" }

          assert_response :success
          assert_select "entry category[term='rating:explicit'][label='Explicit']"
          assert_select "entry summary", text: "1girl solo rating:explicit"
          assert_equal(["1girl solo", "rating:explicit"], response.parsed_body.css("atom|entry atom|content xhtml|p", atom: "http://www.w3.org/2005/Atom", xhtml: "http://www.w3.org/1999/xhtml").map(&:text))
        end

        should "return a 429 error when the user is rate limited" do
          user = create(:user)
          Danbooru.config.stubs(:rate_limits_enabled?).returns(true)
          create(:rate_limit, action: "posts:index:atom", key: user.cache_key, limited: true)

          get_auth posts_path(format: :atom), user, params: { tags: "touhou" }

          assert_response 429
        end

        should "hide restricted posts" do
          Post.update(is_banned: true)
          get posts_path(format: :atom)

          assert_response :success
          assert_select("entry", 0)
          assert_equal(3, Post.count)
        end

        should "show the file URL of Flash posts in the Atom feed" do
          post = create(:post, tag_string: "aaa", file_ext: "swf", media_asset: build(:media_asset, file_ext: "swf"))
          get posts_path(tags: "aaa", format: :atom)

          assert_response :success
          assert_select "entry", 1
          assert_includes(response.body, post.media_asset.original.file_url)
        end
      end

      context "with the .sitemap format" do
        should "render" do
          get posts_path(format: :sitemap)
          assert_response :success
          assert_equal(Post.count, response.parsed_body.css("urlset url loc").size)
        end

        should "include the video and thumbnail of video posts" do
          post = create(:post_with_file, filename: "mp4/test-300x300.mp4")
          get posts_path(format: :sitemap)

          assert_response :success
          assert_includes(response.body, "<video:content_loc>#{post.media_asset.variant("original").file_url}</video:content_loc>")
          assert_includes(response.body, "<video:thumbnail_loc>#{post.media_asset.variant("360x360").file_url}</video:thumbnail_loc>")
        end

        should "leave the file URLs of banned posts out of the sitemap" do
          post = create(:post_with_file, filename: "jpg/test-blank.jpg")
          banned_post = create(:post_with_file, filename: "jpg/test-rotation-180.jpg", is_banned: true)
          get posts_path(format: :sitemap)

          assert_response :success
          assert_includes(response.body, "<loc>#{post_url(post)}</loc>")
          assert_includes(response.body, post.media_asset.variant("original").file_url)
          assert_includes(response.body, "<loc>#{post_url(banned_post)}</loc>")
          assert_not_includes(response.body, banned_post.md5)
        end
      end

      context "with deleted posts" do
        setup do
          @post.update!(is_deleted: true)
        end

        should "not show deleted posts normally" do
          get posts_path
          assert_response :success
          assert_select "#post_#{@post.id}", 0
        end

        should "show deleted posts when searching for status:deleted" do
          get posts_path(tags: "status:deleted")
          assert_response :success
          assert_select "#post_#{@post.id}", 1
        end

        should 'show deleted posts when searching for status:"deleted"' do
          get posts_path(tags: 'status:"deleted"')
          assert_response :success
          assert_select "#post_#{@post.id}", 1
        end

        should "show deleted posts when searching for -status:active" do
          get posts_path(tags: "-status:active")
          assert_response :success
          assert_select "#post_#{@post.id}", 1
        end

        should "show deleted posts when a status metatag is inside a group or an OR" do
          deleted = create(:deleted_post, tag_string: "aaa")
          create(:post, tag_string: "bbb")

          get posts_path(tags: "aaa")
          assert_select "#post_#{deleted.id}", count: 0

          get posts_path(tags: "bbb or status:deleted")
          assert_response :success
          assert_select "#post_#{deleted.id}", count: 1

          get posts_path(tags: "bbb or (aaa -is:active)")
          assert_response :success
          assert_select "#post_#{deleted.id}", count: 1
        end
      end

      context "with restricted posts" do
        setup do
          as(@user) { @post.update!(tag_string: "tagme") }
        end

        should "not show restricted posts if user doesn't have permission" do
          Post.any_instance.stubs(:levelblocked?).returns(true)
          get posts_path
          assert_response :success
          assert_select "#post_#{@post.id}", 0
        end

        should "show restricted posts if user has permission" do
          Post.any_instance.stubs(:levelblocked?).returns(false)
          get_auth posts_path, create(:gold_user)
          assert_response :success
          assert_select "#post_#{@post.id}", 1
        end
      end

      context "with banned paid_reward posts" do
        setup do
          as(@user) { @post.update!(tag_string: "paid_reward", is_banned: true) }
        end

        should "show banned paid_rewards to approvers" do
          get_auth posts_path, create(:approver)
          assert_response :success
          assert_select "#post_#{@post.id}", 1
        end

        should "not show banned paid_rewards to non-approvers" do
          get_auth posts_path, create(:gold_user)
          assert_response :success
          assert_select "#post_#{@post.id}", 0
        end
      end

      context "in safe mode" do
        should "not include the rating:s tag in the page title" do
          Danbooru.config.stubs(:app_name).returns("Safebooru")

          get posts_path(tags: "fate/grand_order", safe_mode: true)
          assert_select "title", text: "Fate/Grand Order | Safebooru"
        end

        should "not show tags from hidden posts in the sidebar" do
          create(:post, tag_string: "aaaa explicit_tag", rating: "e")
          create(:post, tag_string: "aaaa general_tag", rating: "g")
          get posts_path(tags: "aaaa", safe_mode: true)

          assert_select ".search-tag-list a.search-tag", text: "general tag"
          assert_select ".search-tag-list a.search-tag", text: "explicit tag", count: 0
        end

        should "only show posts rated General" do
          general_post = create(:post, tag_string: "aaaa", rating: "g")
          get posts_path(tags: "aaaa", safe_mode: true)

          assert_response :success
          assert_select "article.post-preview", count: 1
          assert_select "#post_#{general_post.id}"
        end

        should "work for a quoted rating metatag" do
          post = create(:post, rating: "g")

          get posts_path, params: { tags: 'rating:"g"', safe_mode: true }

          assert_response :success
          assert_select "#post_#{post.id}", 1
        end

        should "only show rating:g posts for OR searches and negated groups" do
          general_a = create(:post, tag_string: "aaa", rating: "g")
          general_b = create(:post, tag_string: "bbb", rating: "g")
          create(:post, tag_string: "aaa", rating: "s")
          create(:post, tag_string: "bbb", rating: "e")

          assert_equal(4, search_ids("aaa or bbb").size)
          assert_equal([general_b.id, general_a.id], search_ids("aaa or bbb", safe_mode: true))
          assert_equal([general_b.id, general_a.id], search_ids("~aaa ~bbb", safe_mode: true))
          assert_equal([general_b.id, general_a.id], search_ids("-(aaa bbb)", safe_mode: true))
          assert_equal([general_b.id, general_a.id], search_ids("rating:e or rating:g", safe_mode: true))
          assert_equal([], search_ids("rating:e or rating:s", safe_mode: true))
        end
      end

      context "for a search that times out" do
        context "during numbered pagination" do
          should "show the search timeout error page" do
            PostSets::Post.any_instance.stubs(:posts).raises(ActiveRecord::QueryCanceled)

            get posts_path(page: "1")
            assert_response 500
            assert_select "h1", text: "Search Timeout"
          end
        end

        should "suggest faster searches" do
          PostSets::Post.any_instance.stubs(:posts).raises(ActiveRecord::QueryCanceled)

          get posts_path(tags: "touhou")
          assert_response 500
          assert_select "a[href='#{posts_url(tags: "touhou age:<1month")}']"
          assert_select "a[href='#{posts_url(tags: "touhou order:score")}']"
          assert_select "a[href='#{posts_url(tags: "touhou limit:5")}']"
        end

        should "only suggest upgrading to users below Gold" do
          PostSets::Post.any_instance.stubs(:posts).raises(ActiveRecord::QueryCanceled)

          get_auth posts_path, create(:user)
          assert_response 500
          assert_select "a[href='#{new_user_upgrade_path}']", text: "upgrade to Gold"

          get_auth posts_path, create(:gold_user)
          assert_response 500
          assert_select "a[href='#{new_user_upgrade_path}']", text: "upgrade to Gold", count: 0
        end

        context "during sequential pagination" do
          should "show the search timeout error page" do
            PostSets::Post.any_instance.stubs(:posts).raises(ActiveRecord::QueryCanceled)

            get posts_path(page: "a0")
            assert_response 500
            assert_select "h1", text: "Search Timeout"
          end
        end
      end

      should "redirect /post/index, but not the old API" do
        get "/post/index", params: { tags: "touhou rating:g", page: "2" }
        assert_redirected_to "/posts?tags=touhou+rating%3Ag&page=2"

        get "/post/index.json", params: { tags: "touhou" }
        assert_response 404

        get "/post/index.xml", params: { tags: "touhou" }
        assert_response 404
      end

      should "redirect /post/index to the same search for tags with special characters" do
        match = create(:post, tag_string: "a&b #c")
        create(:post, tag_string: "a")

        get "/post/index?tags=a%26b%20%23c&page=1"
        assert_redirected_to "/posts?tags=a%26b+%23c&page=1"
        follow_redirect!

        assert_response :success
        assert_select ".post-preview", count: 1
        assert_select "#post_#{match.id}"
      end

      should "redirect /post/show/:id to the post" do
        get "/post/show/1"
        assert_redirected_to post_path(1)

        get "/post/show/1/touhou-solo"
        assert_redirected_to post_path(1)
      end

      context "with a search: metatag" do
        setup do
          SavedSearch.stubs(:redis).returns(MockRedis.new)
        end

        # Requests set Time.zone to the user's time zone.
        teardown { Time.zone = nil } # rubocop:disable Rails/TimeZoneAssignment

        should "find the user's favorites for a saved fav: search" do
          user = create(:gold_user)
          post = create(:favorite, user: user).post
          query = create(:saved_search, user: user, query: "fav:#{user.name}").query

          SavedSearch.populate(query)
          get_auth posts_path(tags: "search:all", format: :json), user
          assert_response :success
          assert_equal([post.id], response.parsed_body.pluck("id"))
        end

        should "find the posts from the day in the user's time zone for a saved search with a date" do
          user = create(:user, time_zone: "Tokyo")
          create(:saved_search, user: user, query: "date:2026-11-01", label_string: "foo")
          post = create(:post, created_at: Time.utc(2026, 10, 31, 18, 0)) # 2026-11-01 03:00 in Tokyo, 2026-10-31 in the site's time zone
          create(:post, created_at: Time.utc(2026, 11, 1, 18, 0)) # 2026-11-02 03:00 in Tokyo, 2026-11-01 in the site's time zone

          get_auth posts_path(format: :json, tags: "search:foo"), user
          Time.use_zone(Time.zone_default) { perform_enqueued_jobs } # Jobs run in a process that doesn't have the request's time zone.

          get_auth posts_path(format: :json, tags: "search:foo"), user
          assert_equal([post.id], response.parsed_body.pluck("id"))
        end
      end
    end

    context "show_seq action" do
      should "render" do
        posts = create_list(:post, 3)

        get show_seq_post_path(posts[1].id), params: { seq: "prev" }
        assert_redirected_to(posts[2])

        get show_seq_post_path(posts[1].id), params: { seq: "next" }
        assert_redirected_to(posts[0])
      end

      should "return 404 for a post ID that isn't a whole number" do
        create(:post)

        get show_seq_post_path("#{@post.id}abc"), params: { seq: "prev" }
        assert_response 404
      end

      should "return 400 for q and tags params that aren't single values" do
        get show_seq_post_path(@post), params: { seq: "next", q: ["touhou"] }
        assert_response 400

        get show_seq_post_path(@post), params: { seq: "next", tags: { a: "touhou" }}
        assert_response 400
      end

      should "skip banned posts the user can't see" do
        posts = create_list(:post, 5)
        posts[1].update!(is_banned: true)
        posts[3].update!(is_banned: true)

        get_auth show_seq_post_path(posts[2].id), @user, params: { seq: "next" }
        assert_redirected_to(posts[0])

        get_auth show_seq_post_path(posts[2].id), @user, params: { seq: "prev" }
        assert_redirected_to(posts[4])
      end

      should "fall back to the adjacent post if no visible posts are found" do
        posts = create_list(:post, 3)
        posts[1].update!(is_banned: true)

        get_auth show_seq_post_path(posts[2].id), @user, params: { seq: "next", q: "status:banned" }
        assert_redirected_to(post_path(posts[1], q: "status:banned"))
      end

      should "not skip banned posts for approvers" do
        posts = create_list(:post, 3)
        posts[1].update!(is_banned: true)

        get_auth show_seq_post_path(posts[2].id), create(:approver), params: { seq: "next" }
        assert_redirected_to(posts[1])
      end

      should "skip levelblocked posts" do
        stub_const(Post, :RESTRICTED_TAGS_REGEX, /(?:^| )restricted_tag(?:$| )/) do
          posts = [create(:post), create(:post, tag_string: "restricted_tag"), create(:post)]

          get_auth show_seq_post_path(posts[2].id), @user, params: { seq: "next" }
          assert_redirected_to(posts[0])

          get_auth show_seq_post_path(posts[2].id), create(:gold_user), params: { seq: "next" }
          assert_redirected_to(posts[1])
        end
      end

      context "with a search" do
        setup do
          @posts = [create(:post, tag_string: "touhou"), create(:post, tag_string: "solo"), create(:post, tag_string: "touhou")]
        end

        should "keep searching for the q param after going to the next post" do
          get show_seq_post_path(@posts[2]), params: { seq: "next", q: "touhou" }
          assert_redirected_to(post_path(@posts[0], q: "touhou"))
        end

        should "return 400 for an empty array in the tags param" do
          get "/posts/#{@posts[2].id}/show_seq?seq=next&tags[]"
          assert_response 400
        end
      end

      should "stay on the same post when the search has a syntax error" do
        posts = create_list(:post, 2)

        get show_seq_post_path(posts[1]), params: { seq: "next", q: "(" }
        assert_redirected_to(post_path(posts[1], q: "("))
      end

      should "include deleted posts when the search asks for them" do
        posts = [create(:post, tag_string: "touhou"), create(:deleted_post, tag_string: "touhou"), create(:post, tag_string: "touhou")]

        get_auth show_seq_post_path(posts[2]), @user, params: { seq: "next", q: "touhou status:any" }
        assert_redirected_to post_path(posts[1], q: "touhou status:any")
      end
    end

    context "random action" do
      should "render" do
        get random_posts_path, params: { tags: "aaaa" }
        assert_redirected_to(post_path(@post, q: "aaaa"))
      end

      should "render for a ordfav: search" do
        @post = as(@user) { create(:post, tag_string: "fav:me") }
        get random_posts_path, params: { tags: "ordfav:#{@user.name}" }

        assert_redirected_to(post_path(@post, q: "ordfav:#{@user.name}"))
      end

      should "return a random post for an ordfav: search combined with a count" do
        post = create(:comment).post
        create(:favorite, post: post, user: @user)
        create(:favorite, post: @post, user: @user)

        get random_posts_path(tags: "ordfav:#{@user.name} comment_count:>0", format: :json)
        assert_response :success
        assert_equal(post.id, response.parsed_body["id"])
      end

      should "render for a ordvote: search" do
        @post = as(@user) { create(:post, tag_string: "downvote:me") }
        get_auth random_posts_path(tags: "ordvote:#{@user.name}"), @user

        assert_redirected_to(post_path(@post, q: "ordvote:#{@user.name}"))
      end

      should "return 400 for a tags param that isn't a string" do
        get random_posts_path, params: { tags: ["aaaa"] }
        assert_response 400

        get random_posts_path, params: { tags: { a: "aaaa" }}
        assert_response 400
      end

      should "return a 404 when no random posts can be found" do
        get random_posts_path, params: { tags: "qoigjegoi" }
        assert_response 404
      end

      should "return 400 for an empty array in the tags param" do
        get "/posts/random?tags[]"
        assert_response 400
      end

      should "redirect to a random post without tags or with blank tags" do
        get random_posts_path
        assert_redirected_to post_path(@post)

        get "/posts/random?tags="
        assert_response :redirect
        assert_equal("/posts/#{@post.id}", URI.parse(response.location).path)
      end
    end

    context "show action" do
      should "render" do
        get post_path(@post), params: { id: @post.id }

        assert_response :success
        assert_select ".image-container[data-id='#{@post.id}']"
        assert_select "#post-info-id", text: /ID: #{@post.id}/
      end

      # XXX The status column isn't backfilled yet, so it can be wrong for old posts.
      should "not include the status in the API" do
        get post_path(@post), as: :json

        assert_response :success
        assert_not_includes(response.parsed_body.keys, "status")
      end

      should "not repeat the search query in the login links for anonymous users" do
        create_list(:comment, 2, post: @post)
        get post_path(@post, q: "touhou")

        assert_response :success
        assert_select "a.post-upvote-link[href=?]", login_path(url: post_path(@post))
        assert_select "a.comment-upvote-link[href=?]", login_path(url: post_path(@post)), count: 2
        assert_select "a.comment-downvote-link[href=?]", login_path(url: post_path(@post)), count: 2
        assert_select "a[href=?]", login_path(url: post_path(@post, q: "touhou")), count: 1 # the navbar's login link
      end

      should "leave invalid page and group_by params out of the comment login links for anonymous users" do
        create_list(:comment, 2, post: @post)
        get post_path(@post, page: "1#{"x" * 200}", group_by: "x" * 200)

        assert_response :success
        assert_select "a.comment-upvote-link[href=?]", login_path(url: post_path(@post)), count: 2
      end

      should "not link to danbooru.donmai.us when the post is hidden by safe mode" do
        @post = create(:post, rating: "e")
        get post_path(@post, safe_mode: true)

        assert_response :success
        assert_select ".image-container p", text: /Disable safe mode to view it/
        assert_select ".image-container a[href='https://danbooru.donmai.us']", count: 0
      end

      should "show previews of the child posts" do
        create_list(:post, 3, parent: @post)

        get post_path(@post)

        assert_response :success
        assert_select ".post-notice-parent .post-preview", count: 4
      end

      should "only show deleted child posts when the parent is deleted or the user chose to see them" do
        create(:deleted_post, parent: @post)

        get post_path(@post)
        assert_response :success
        assert_select ".post-notice-parent", count: 0

        get_auth post_path(@post), create(:user, show_deleted_children: true)
        assert_response :success
        assert_select ".post-notice-parent .post-preview", count: 2

        create(:post, parent: @post)
        get_auth post_path(@post), create(:user)
        assert_response :success
        assert_select ".post-notice-parent .post-preview", count: 2

        as(@user) { @post.delete!("test", user: @user) }
        get_auth post_path(@post), create(:user)
        assert_response :success
        assert_select ".post-notice-parent .post-preview", count: 3
      end

      should "say when the parent post is deleted" do
        parent = create(:deleted_post)
        child = create(:post, parent: parent)

        get post_path(child)

        assert_response :success
        assert_select ".post-notice-child", text: /belongs to a parent \(deleted\)/
      end

      should "only show the approval buttons to approvers" do
        post = create(:post, is_pending: true)

        get_auth post_path(post), create(:approver_user)
        assert_response :success
        assert_select ".post-notice-pending a[href=?]", post_approvals_path(post_id: post.id), text: "Approve", count: 1

        get_auth post_path(post), create(:user)
        assert_response :success
        assert_select ".post-notice-pending", count: 1
        assert_select ".post-notice-pending a[href=?]", post_approvals_path(post_id: post.id), count: 0
      end

      should "use singular verbs when one approver disapproved of the post for each reason" do
        post = create(:pending_post)
        create(:post_disapproval, post: post, reason: "breaks_rules")
        create(:post_disapproval, post: post, reason: "poor_quality")
        get_auth post_path(post), create(:approver_user)

        assert_response :success
        assert_select ".post-notice-pending p", text: /reviewed by 2 approvers\.\s+1 believes it breaks the rules\.\s+1 believes it has poor quality\./
      end

      should "use plural verbs when several approvers disapproved of the post for each reason" do
        post = create(:pending_post)
        create_list(:post_disapproval, 2, post: post, reason: "breaks_rules")
        create_list(:post_disapproval, 2, post: post, reason: "poor_quality")
        get_auth post_path(post), create(:approver_user)

        assert_response :success
        assert_select ".post-notice-pending p", text: /reviewed by 4 approvers\.\s+2 believe it breaks the rules\.\s+2 believe it has poor quality\./
      end

      should "show who approved the post" do
        approver = create(:approver)
        @post.update!(approver: approver)
        get post_path(@post)

        assert_response :success
        assert_select "#post-info-approver a[href=?]", user_path(approver), text: approver.name
        assert_select "#post-info-approver a[href=?]", posts_path(tags: "approver:#{approver.name}")
      end

      should "show the appeal reason for an appealed post" do
        appeal = create(:post_appeal, reason: "good post")
        get post_path(appeal.post)

        assert_response :success
        assert_select "#post-info-status", text: /Status:\s+Appealed/
        assert_select ".post-notice-pending", text: /This post was appealed and is pending approval/
        assert_select ".post-notice-pending .post-appeal-reason", text: /good post/
      end

      should "show the number of sibling posts" do
        create_list(:post, 3, parent: @post)
        get post_path(@post.children.first)

        assert_response :success
        assert_select ".post-notice-child", text: /belongs to a parent\s+and has 2 siblings/
      end

      should "only show deleted sibling posts when the parent is deleted or the user chose to see them" do
        child = create(:post, parent: @post)
        create(:post, parent: @post)
        create(:deleted_post, parent: @post)

        get post_path(child)
        assert_select ".post-notice-child", text: /has 1 sibling/
        assert_select ".post-notice-child .post-preview", count: 3

        get_auth post_path(child), create(:user, show_deleted_children: true)
        assert_select ".post-notice-child", text: /has 2 siblings/
        assert_select ".post-notice-child .post-preview", count: 4

        @post.update!(is_deleted: true)
        get_auth post_path(child), create(:user)
        assert_select ".post-notice-child", text: /has 2 siblings/
        assert_select ".post-notice-child .post-preview", count: 4
      end

      should "show a deleted child post together with its siblings on its own page" do
        parent = create(:post)
        create(:post, parent: parent)
        deleted_child = create(:deleted_post, parent: parent)

        get_auth post_path(deleted_child), create(:user, show_deleted_children: false)

        assert_response :success
        assert_select ".post-notice-child", text: /belongs to a parent\s+and has 1 sibling\b/
        assert_select ".post-notice-child .post-preview", count: 3
        assert_select ".post-notice-child .current-post", count: 1
        assert_select ".post-notice-child .current-post[data-id='#{deleted_child.id}']"
      end

      should "show the navigation bar above the image for users who prefer it there" do
        as(@user) { create(:pool).add!(@post) }

        get_auth post_path(@post), @user
        assert_select ".image-container ~ .post-notice-search", count: 1

        @user.update!(new_post_navigation_layout: false)
        get_auth post_path(@post), @user
        assert_response :success
        assert_select ".post-notice-search", count: 1
        assert_select ".post-notice-search ~ .image-container", count: 1
      end

      should "not show the comment section when comments are disabled" do
        create(:comment, post: @post)
        get post_path(@post)
        assert_select "#comments article.comment"
        assert_select "link[type='application/atom+xml']"

        Danbooru.config.stubs(:comments_enabled?).returns(false)
        get post_path(@post)
        assert_response :success
        assert_select "#comments", count: 0
        assert_select "a[href='#comments']", count: 0
        assert_select "link[type='application/atom+xml']", count: 0
      end

      should "embed the notes in the image for posts with embedded notes" do
        get post_path(@post)
        assert_select ".embedded-notes", count: 0

        @post.update!(has_embedded_notes: true)
        get post_path(@post)
        assert_response :success
        assert_select ".image-container .embedded-notes"
        assert_select "meta[name=post-has-embedded-notes][content=true]"
      end

      should "send a Reportbooru beacon to count post views" do
        get post_path(@post)
        assert_select "meta[name=reportbooru-beacon]", count: 0

        Danbooru.config.stubs(:reportbooru_server).returns("http://localhost:1234")
        Danbooru.config.stubs(:reportbooru_key).returns("secret")
        get post_path(@post)
        assert_response :success
        assert_select "meta[name=reportbooru-beacon][content='http://localhost:1234/post_views']"
      end

      should "embed Flash files in a sandboxed iframe" do
        post = create(:post, file_ext: "swf", media_asset: build(:media_asset, file_ext: "swf"))
        get post_path(post)

        assert_response :success
        assert_select "iframe.flash-player[sandbox=allow-scripts][srcdoc*=?]", post.media_asset.variant(:original).file_url
      end

      should "render the mark as translated form" do
        get_auth post_path(@post), @user
        assert_response :success
        assert_select "#mark-as-translated-section input.button-primary[type=submit][value=?]", "Mark as translated"
      end

      should "show a cancel button on the new comment form" do
        get_auth post_path(@post), @user

        assert_response :success
        assert_select ".new-comment form button[name=cancel]", text: "Cancel"
      end

      should "respect the user's tagged filenames setting in the post's image URL" do
        post = create(:post, tag_string: "touhou chen", media_asset: build(:media_asset, image_width: 500, image_height: 500))
        Danbooru.config.stubs(:media_asset_file_url).returns("/untagged.jpg")
        Danbooru.config.stubs(:media_asset_file_url).with(anything, post.seo_tags).returns("/tagged.jpg")

        get_auth post_path(post), create(:user, disable_tagged_filenames: false)
        assert_select "#image[src$='/tagged.jpg']"

        get_auth post_path(post), create(:user, disable_tagged_filenames: true)
        assert_select "#image[src$='/untagged.jpg']"
      end

      should "use the user's default image size for a ugoira" do
        user = create(:user, default_image_size: "original")
        post = create(:post, file_ext: "zip", media_asset: build(:media_asset, file_ext: "zip", duration: 2))
        get_auth post_path(post), user
        assert_select ".video-component[data-quality=original]"
      end

      should "use the user's default image size for an image" do
        asset = create(:media_asset, image_width: 2000, image_height: 3000)
        post = create(:post, md5: asset.md5, media_asset: asset, image_width: 2000, image_height: 3000)

        get_auth post_path(post), create(:user, default_image_size: "large")
        assert_select "#image[src*='sample-#{post.md5}'][width='850'][height='1275']", count: 1

        get_auth post_path(post), create(:user, default_image_size: "original")
        assert_select "#image[src*='#{post.md5}'][width='2000'][height='3000']", count: 1
        assert_select "#image[src*='sample-']", count: 0
      end

      # Firefox restores the visible fields after a reload, but not the hidden old_* fields they're compared to.
      should "keep the browser from restoring old values in the post edit form" do
        get_auth post_path(create(:post)), create(:user)

        assert_response :success
        assert_select "form[autocomplete='off'] input[name='post[old_tag_string]'], form[autocomplete='off'] textarea[name='post[old_tag_string]']", count: 1
      end

      should "shorten links to a post in comments, and drop the search it was opened from" do
        comment = create(:comment, post: @post, body: "http://www.example.com/posts/#{@post.id}?q=touhou")

        get_auth post_path(@post), @user

        assert_response :success
        assert_select "#comment_#{comment.id} .body a[href=?]", "/posts/#{@post.id}", text: "post ##{@post.id}", count: 1
      end

      should "return 400 for a q param that's a hash" do
        get post_path(@post), params: { q: { a: "touhou" }}
        assert_response 400
      end

      context "with everything" do
        setup do
          @admin = create(:admin_user)
          @approver = create(:approver_user)

          as(@user) do
            @post.update!(tag_string: "1girl solo highres blah 2001")
            Tag.find_by_name("1girl").update(post_count: 20_000)
            Tag.find_by_name("solo").update(post_count: 2_000)
            Tag.find_by_name("blah").update(post_count: 1)

            @pool = create(:pool)
            @pool.add!(@post)

            @favgroup = create(:favorite_group, post_ids: [@post.id])

            @comment = create(:comment, post: @post, creator: @admin)
            create(:comment_vote, comment: @comment, user: @user)

            create(:note, post: @post)
            create(:artist_commentary, post: @post)
            create(:post_flag, post: @post, creator: @user)
            # create(:post_appeal, post: @post, creator: @user)
            create(:post_vote, post: @post, user: @user)
            create(:favorite, post: @post, user: @user)
            create(:moderation_report, model: @comment, creator: @approver)
          end
        end

        should "render a post whose artist commentary has deeply nested DText" do
          @post.artist_commentary.update!(original_description: %{#{"[expand]\n" * 100}#{"*" * 100} "#{"[b]" * 100}x":[http://example.com]})
          get post_path(@post)

          assert_response :success
        end

        should "list the post's notes from oldest to newest" do
          notes = as(@user) { create_list(:note, 3, post: @post) }
          as(@user) { notes.first.update!(body: "edited") }
          get post_path(@post)

          assert_response :success
          assert_equal(@post.notes.pluck(:id).sort, css_select("#notes article").map { |article| article["data-id"].to_i })
        end

        should "render a post that has a note with too many HTML attributes" do
          as(@user) { build(:note, post: @post, body: "<b #{(1..401).map { |n| "a#{n}" }.join(" ")}>x</b>").save!(validate: false) }
          get post_path(@post)

          assert_response :success
          assert_select "#notes article", text: %r{\A<b a1 a2 .*>x</b>\z}
        end

        should "render a post that has a note with too many unclosed HTML tags" do
          as(@user) { build(:note, post: @post, body: "<p><b #{(1..400).map { |n| "a#{n}" }.join(" ")}>#{"<p>x" * 700}").save!(validate: false) }
          get post_path(@post)

          assert_response :success
        end

        should "render for an anonymous user" do
          get post_path(@post)

          assert_response :success
          assert_select "img#image"
        end

        should "render for a member" do
          get_auth post_path(@post), @user

          assert_response :success
          assert_select "img#image"
        end

        should "render for a builder" do
          get_auth post_path(@post), @approver

          assert_response :success
          assert_select "img#image"
        end

        should "render for an admin" do
          get_auth post_path(@post), @admin

          assert_response :success
          assert_select "img#image"
        end

        should "render for a builder with a search query" do
          get_auth post_path(@post, q: "tagme"), @approver

          assert_response :success
          assert_select "img#image"
        end

        should "render the flag edit link for the flagger" do
          get_auth post_path(@post), @user

          assert_response :success
          assert_select ".post-flag-reason a:first", "edit"
        end

        should "render html attributes correctly" do
          get_auth post_path(@post), @user

          assert_response :success
          assert_select "body[data-post-id=#{@post.id}]" do |element|
            assert_match(/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}.\d{6}[+-]\d{2}:\d{2}$/, element.attribute("data-post-created-at").value)
            assert_equal "true", element.attribute("data-current-user-is-member").value
            assert_equal "false", element.attribute("data-current-user-is-anonymous").value
            assert_equal @user.level.to_s, element.attribute("data-current-user-level").value
            assert_nil element.attribute("data-current-user-ip-addr")
          end
        end

        should "escape quotes and backslashes in the source search link in the tooltip" do
          @post.update!(source: 'a "b" c\\')
          get_auth post_path(@post, variant: "tooltip", preview: "true"), @user

          assert_response :success
          assert_select "a.post-tooltip-source[href=?]", posts_path(tags: 'source:"a \"b\" c\\\\"')
        end

        should "escape quotes and backslashes in the file source search link in the tooltip" do
          @post.update!(source: 'file://C:\\a "b"\\')
          get_auth post_path(@post, variant: "tooltip", preview: "true"), @user

          assert_response :success
          assert_select "a.post-tooltip-source[href=?]", posts_path(tags: 'source:"file://C:\\\\a \"b\"\\\\"')
        end

        should "show flags and disapproval messages in the tooltip to approvers, without who made them" do
          post = create(:post)
          flag = create(:post_flag, post: post, reason: "bad crop")
          disapproval = create(:post_disapproval, post: post, message: "blurry")
          get_auth post_path(post, variant: "tooltip"), create(:approver)

          assert_response :success
          assert_select ".post-tooltip-flag", text: /bad crop/
          assert_select ".post-tooltip-disapprovals", text: /blurry/
          assert_select "a[href='#{user_path(flag.creator)}']", count: 0
          assert_select "a[href='#{user_path(disapproval.user)}']", count: 0
        end

        should "show who made flags and disapprovals in the tooltip to mods" do
          post = create(:post)
          flag = create(:post_flag, post: post, reason: "bad crop")
          disapproval = create(:post_disapproval, post: post, message: "blurry")
          get_auth post_path(post, variant: "tooltip"), create(:moderator_user)

          assert_response :success
          assert_select ".post-tooltip-flag a[href='#{user_path(flag.creator)}']", text: flag.creator.name
          assert_select ".post-tooltip-disapprovals a[href='#{user_path(disapproval.user)}']", text: disapproval.user.name
        end

        should "not show flags or disapproval messages in the tooltip to members" do
          post = create(:post)
          create(:post_flag, post: post, reason: "bad crop")
          create(:post_disapproval, post: post, message: "blurry")
          get_auth post_path(post, variant: "tooltip"), @user

          assert_response :success
          assert_select ".post-tooltip-flag", count: 0
          assert_select ".post-tooltip-disapprovals", count: 0
        end

        should "show appeals in the tooltip to approvers" do
          post = create(:deleted_post)
          appeal = create(:post_appeal, post: post, reason: "good post")
          get_auth post_path(post, variant: "tooltip"), create(:approver)

          assert_response :success
          assert_select ".post-tooltip-appeal", text: /good post/
          assert_select ".post-tooltip-appeal a[href='#{user_path(appeal.creator)}']", text: appeal.creator.name
        end

        should "not count deleted comments in the tooltip" do
          post = create(:post)
          create(:comment, post: post)
          create(:comment, post: post, is_deleted: true)
          get_auth post_path(post, variant: "tooltip"), @user

          assert_response :success
          assert_select ".post-tooltip-comments", text: "1"
        end

        should "link to a search for posts without a source in the tooltip" do
          @post.update!(source: "")
          get_auth post_path(@post, variant: "tooltip"), @user

          assert_response :success
          assert_select "a.post-tooltip-source[title='no source'][href=?]", posts_path(tags: "source:none")
        end

        should "render the tooltip without the preview param" do
          get_auth post_path(@post, variant: "tooltip"), @user

          assert_response :success
          assert_select ".post-tooltip-body:not(.has-preview)"
        end

        should "find a post whose source is the word none, and not posts without a source" do
          post = create(:post, source: "none")
          create(:post, source: "")

          get post_path(post, variant: "tooltip")
          get css_select("a.post-tooltip-source").first["href"]

          assert_response :success
          assert_equal([post.id.to_s], css_select(".post-preview").pluck("data-id"))
        end

        should "find a post whose source is a network path that starts with two backslashes" do
          post = create(:post, source: '\\\\server\\share\\a.jpg')
          create(:post, source: '\\server\\share\\a.jpg')
          assert_equal(20, post.source.length) # Two backslashes, then server, share, and a.jpg.

          get post_path(post, variant: "tooltip")
          get css_select("a.post-tooltip-source").first["href"]

          assert_response :success
          assert_equal([post.id.to_s], css_select(".post-preview").pluck("data-id"))
        end
      end

      context "a deleted post" do
        should "say that the post was deleted" do
          @post.delete!("no", user: @user)
          get post_path(@post)

          assert_response :success
          assert_select "#post-info-status", text: /Deleted/
          assert_select ".post-notice-deleted", text: /This post was deleted/
        end
      end

      context "a banned post" do
        setup do
          @post.update!(is_banned: true)
        end

        should "return 451 for html" do
          get_auth post_path(@post), @user

          assert_response 451
        end

        should "show the post to approvers, with the option to unban it" do
          get_auth post_path(@post), create(:approver)

          assert_response :success
          assert_select "#post-info-status", text: /Active\s+Banned/
          assert_select ".post-notice-banned", text: /This page has been removed because of a takedown request or rule violation/
          assert_select "#post-option-unban a[href=?]", unban_moderator_post_post_path(@post)
          assert_select "#post-option-ban", count: 0
        end

        should "render for tooltip" do
          get_auth post_path(@post, variant: "tooltip", preview: "true"), @user

          assert_response :success
          assert_select ".post-tooltip-header"
        end

        should "render for json" do
          get_auth post_path(@post), @user, as: :json

          assert_response :success
          assert_equal(@post.id, response.parsed_body["id"])
          assert_equal(@post.tag_string, response.parsed_body["tag_string"])
        end
      end

      should "return 404 for an ID that ends in letters" do
        post = as(@user) { create(:post) }
        get "/posts/#{post.id}asd"

        assert_response 404
      end

      context "a nonexistent post id" do
        should "return 404" do
          get post_path(id: 9_999_999)

          assert_response 404
        end
      end

      context "for a video post" do
        should "ignore a start time that isn't a number" do
          post = create(:post, file_ext: "mp4", media_asset: build(:media_asset, file_ext: "mp4", duration: 1.0))

          get post_path(post, time: ["1"])
          assert_response :success
          assert_select "#image[data-start-time='0.0']"

          get post_path(post, time: { x: "1" })
          assert_response :success
          assert_select "#image[data-start-time='0.0']"

          get post_path(post, time: "1e400")
          assert_response :success
          assert_select "#image[data-start-time='0.0']"
        end

        should "render" do
          post = create(:post, file_ext: "mp4", media_asset: build(:media_asset, file_ext: "mp4", duration: 1.0))
          get_auth post_path(post), @user

          assert_response :success
          assert_select "#image.video-component"
        end

        should "include the tags in the video filenames unless tagged filenames are disabled" do
          post = create(:post, file_ext: "mp4", tag_string: "touhou chen", media_asset: build(:media_asset, file_ext: "mp4", duration: 1.0))
          Danbooru.config.stubs(:media_asset_file_url).returns("/untagged.mp4")
          Danbooru.config.stubs(:media_asset_file_url).with(anything, post.seo_tags).returns("/tagged.mp4")

          get_auth post_path(post), @user
          assert_response :success
          assert_select "#image video.video-variant[src$='/tagged.mp4']"

          @user.update!(disable_tagged_filenames: true)
          get_auth post_path(post), @user
          assert_response :success
          assert_select "#image video.video-variant[src$='/untagged.mp4']"
          assert_not_select "#image video.video-variant[src$='/tagged.mp4']"
        end
      end

      context "with pools" do
        should "render the pool list" do
          as(@user) { @post.update(tag_string: "newpool:comic") }
          get post_path(@post)

          assert_response :success
          assert_select ".pool-navbar .pool-name", /Pool: comic/
        end
      end

      context "in api responses" do
        should "not include restricted attributes" do
          Post.any_instance.stubs(:visible?).returns(false)
          get_auth post_path(@post), @user, as: :json

          assert_response :success
          assert_nil(response.parsed_body["md5"])
          assert_nil(response.parsed_body["file_url"])
          assert_nil(response.parsed_body.dig("media_asset", "md5"))
          assert_nil(response.parsed_body.dig("media_asset", "pixel_hash"))
        end
      end

      context "with a non-web source" do
        should "show the source as text" do
          @post.update!(source: "Blog.")
          get post_path(@post)

          assert_response :success
          assert_select "#post-info-source", text: /Blog\./
          assert_select "#post-info-source a[href='Blog.']", count: 0
        end
      end

      context "for a user in another time zone" do
        # Requests set Time.zone to the user's time zone.
        teardown { Time.zone = nil } # rubocop:disable Rails/TimeZoneAssignment

        should "link the date on the post page and in the tooltip to the posts from that day in the user's time zone" do
          user = create(:user, time_zone: "Tokyo")
          post = create(:post, created_at: Time.utc(2026, 10, 31, 16, 0)) # 2026-11-01 01:00 in Tokyo

          get_auth post_path(post), user
          assert_response :success
          assert_select "#post-info-date a[href=?]", posts_path(tags: "date:2026-11-01")

          get_auth post_path(post, variant: "tooltip"), user
          assert_response :success
          assert_select "a.post-tooltip-date[href=?]", posts_path(tags: "date:2026-11-01")

          get_auth posts_path(format: :json, tags: "date:2026-11-01"), user
          assert_equal([post.id], response.parsed_body.pluck("id"))
        end
      end

      should "return logged-out users to the post after logging in to vote from the tooltip" do
        post = create(:post)
        get post_path(post, variant: "tooltip", preview: "true")

        assert_response :success
        assert_select ".post-tooltip-header a.post-upvote-link[href=?]", login_path(url: post_path(post)), count: 1
        assert_select ".post-tooltip-header a.post-downvote-link[href=?]", login_path(url: post_path(post)), count: 1
      end
    end

    context "create action" do
      should "create a post" do
        @post = create_post!(rating: "s", tag_string: "test")

        assert_redirected_to @post
        assert_equal("s", @post.rating)
        assert_equal("test", @post.tag_string)
      end

      should "create a post for a PNG whose description is a number" do
        media_asset = build(:media_asset, file_ext: "png", media_metadata: build(:media_metadata, file: "test/files/png/test-numeric-description.png"))
        create_post!(tag_string: "test", media_asset: media_asset)

        assert_redirected_to Post.last
      end

      should "not allow upload or media asset IDs inside the post params" do
        assert_no_difference("Post.count") do
          create_post!(upload_media_asset_id: 1, media_asset_id: 1, upload_id: 1)
        end

        assert_response 403
      end

      should "not allow posting another user's upload" do
        asset = create(:upload_media_asset)

        assert_no_difference("Post.count") do
          post_auth posts_path, @user, params: { upload_media_asset_id: asset.id, post: { rating: "q", tag_string: "tagme" }}
          assert_response 403
        end
      end

      should "not allow banned users to post their own uploads" do
        assert_no_difference("Post.count") do
          create_post!(user: create(:banned_user))
          assert_response 403
        end
      end

      should "re-render the upload page if the upload fails" do
        @post = create_post!(rating: "z", tag_string: "tagme")
        assert_response :success
      end

      should "re-render the upload page if the rating is not selected" do
        assert_no_difference("Post.count") do
          @post = create_post!(rating: "", tag_string: "tagme")
        end

        assert_response :success
        assert_equal("Rating not selected", flash[:notice])
      end

      should "re-render the upload page with the tags as they were typed if the parent ID is invalid" do
        upload = create(:upload, uploader: @user, media_asset_count: 1, status: "completed")
        asset = create(:upload_media_asset, upload: upload, status: "active")

        assert_no_difference("Post.count") do
          post_auth posts_path, @user, params: { upload_media_asset_id: asset.id, post: { rating: "q", tag_string: "test parent:999999999" }}
        end

        assert_response :success
        assert_select "textarea[name='post[tag_string]']", text: "test parent:999999999"
      end

      should "merge the tags and redirect to the original post if the upload is a duplicate of an existing post" do
        media_asset = create(:media_asset)
        post1 = create_post!(rating: "s", tag_string: "post1", media_asset: media_asset)
        post2 = create_post!(rating: "e", tag_string: "post2", media_asset: media_asset)

        assert_redirected_to post1
        assert_equal("post1 post2", post1.reload.tag_string)
        assert_equal("e", post1.rating)
      end

      should "show the original post's warnings if the upload is a duplicate of an existing post" do
        media_asset = create(:media_asset)
        post = create_post!(tag_string: "post1", media_asset: media_asset)
        create_post!(tag_string: "post1 newpool:foo,bar", media_asset: media_asset)

        assert_redirected_to post
        assert_match(/Duplicate of post ##{post.id}; merging tags.*Couldn't create pool: Name cannot contain commas/m, flash[:notice])
      end

      should "show an error when posting a file that failed to upload" do
        assert_no_difference("Post.count") do
          create_post!(user: @user, media_asset: create(:media_asset, status: "failed"))
        end

        assert_response :success
        assert_equal("The file isn't available. It may have failed to upload or been deleted. Try uploading it again", flash[:notice])
      end

      should "return a 422 error when posting a deleted file in the API" do
        upload = create(:upload, uploader: @user, media_asset_count: 1, status: "completed")
        asset = create(:upload_media_asset, upload: upload, media_asset: create(:media_asset, status: "deleted"))

        assert_no_difference("Post.count") do
          post_auth posts_path(format: :json), @user, params: { upload_media_asset_id: asset.id, post: { rating: "q", tag_string: "tagme" }}
        end

        assert_response 422
        assert_equal(["The file isn't available. It may have failed to upload or been deleted. Try uploading it again"], response.parsed_body.dig("errors", "base"))
      end

      should "return a 422 error when posting a file that's still processing in the API" do
        upload = create(:upload, uploader: @user, status: "processing", media_asset_count: 1, upload_media_assets: [build(:upload_media_asset, media_asset: nil, status: "pending")])

        assert_no_difference("Post.count") do
          post_auth posts_path(format: :json), @user, params: { upload_media_asset_id: upload.upload_media_assets.first.id, post: { rating: "g", tag_string: "tagme" }}
        end

        assert_response 422
        assert_equal(["The file isn't available. It may have failed to upload or been deleted. Try uploading it again"], response.parsed_body.dig("errors", "base"))
      end

      should "re-render the upload form with the tags as they were typed when the file failed or was deleted" do
        upload = create(:upload, uploader: @user, media_asset_count: 1, status: "completed")
        asset = create(:upload_media_asset, upload: upload, status: "active", media_asset: create(:media_asset, status: "failed"))

        assert_no_difference("Post.count") do
          post_auth posts_path, @user, params: { upload_media_asset_id: asset.id, post: { rating: "q", tag_string: "tagme" }}
        end

        assert_response :success
        assert_select "textarea[name='post[tag_string]']", text: "tagme"
      end

      should "show the original post's errors if merging tags into a duplicate fails" do
        media_asset = create(:media_asset)
        post = create_post!(tag_string: "post1", media_asset: media_asset)
        create_post!(tag_string: "post2 parent:abc", media_asset: media_asset)

        assert_redirected_to post
        assert_equal("Duplicate of post ##{post.id}; couldn't merge tags: Could not update parent (parent:abc is not a valid post ID)", flash[:notice])
        assert_equal("post1", post.reload.tag_string)
      end

      should "keep an edit saved after the original post was loaded when merging tags into a duplicate" do
        media_asset = create(:media_asset)
        post1 = create_post!(rating: "s", tag_string: "post1", media_asset: media_asset)
        stale_post = Post.find(post1.id)
        Post.stubs(:find_by!).with(md5: post1.md5).returns(stale_post)
        as(create(:user)) { post1.update!(tag_string: "post1 zzzz") }

        create_post!(rating: "s", tag_string: "post2", media_asset: media_asset)

        assert_equal("post1 post2 zzzz", post1.reload.tag_string)
        assert_equal(1, Tag.find_by_name("zzzz").post_count)
      end

      should "not let a user remove restricted tags from a duplicate they can't see" do
        stub_const(Post, :RESTRICTED_TAGS_REGEX, /(?:^| )restricted_tag(?:$| )/) do
          media_asset = create(:media_asset)
          post1 = create_post!(user: create(:gold_user), rating: "s", tag_string: "restricted_tag", media_asset: media_asset)
          create_post!(rating: "g", tag_string: "-restricted_tag", media_asset: media_asset)

          assert_equal("restricted_tag", post1.reload.tag_string)
          assert_equal("s", post1.rating)
        end
      end

      should "not let a user in safe mode change the rating of a duplicate they can't see" do
        media_asset = create(:media_asset)
        post1 = create_post!(rating: "e", tag_string: "post1", media_asset: media_asset)
        create_post!(user: create(:user, enable_safe_mode: true), rating: "g", tag_string: "post2", media_asset: media_asset)

        assert_equal("e", post1.reload.rating)
        assert_equal("post1", post1.tag_string)
      end

      should "set the parent of a duplicate" do
        media_asset = create(:media_asset)
        post1 = create_post!(media_asset: media_asset)
        create_post!(media_asset: media_asset, parent_id: @post.id)

        assert_redirected_to post1
        assert_equal(@post, post1.reload.parent)
      end

      should "show an error for a duplicate when the parent_id isn't a post ID" do
        post1 = create_post!(user: @user)
        create_post!(user: @user, media_asset: post1.media_asset, parent_id: "#{create(:post).id}abc")

        assert_redirected_to post1
        assert_match(/couldn't merge tags: Parent is not a valid post ID/, flash[:notice])
        assert_nil(post1.reload.parent_id)
      end

      should "show an error for a duplicate when the parent_id is false" do
        post1 = create_post!(user: @user)
        asset = create(:upload_media_asset, upload: build(:upload, uploader: @user, media_asset_count: 1, status: "completed"), media_asset: post1.media_asset)
        post_auth posts_path, @user, params: { upload_media_asset_id: asset.id, post: { rating: "q", tag_string: "tagme", parent_id: false }}, as: :json

        assert_match(/couldn't merge tags: Parent is not a valid post ID/, flash[:notice])
      end

      should "not clobber the parent_id of a duplicate" do
        parent_post = create_post!(rating: "s", media_asset: create(:media_asset))
        media_asset = create(:media_asset)
        post1 = create_post!(rating: "s", parent_id: parent_post.id, media_asset: media_asset)
        create_post!(rating: "s", parent_id: nil, media_asset: media_asset)

        assert_redirected_to post1
        assert_equal(parent_post.id, post1.reload.parent_id)
      end

      should "apply metatags to a duplicate" do
        media_asset = create(:media_asset)
        post1 = create_post!(rating: "s", media_asset: media_asset)
        create_post!(rating: "s", tag_string: "fav:me", media_asset: media_asset)

        assert_redirected_to post1
        assert_equal(1, post1.reload.favorites.count)
      end

      should "merge tags if rating was forgotten" do
        media_asset = create(:media_asset)
        post1 = create_post!(rating: "s", tag_string: "post1", media_asset: media_asset)
        create_post!(rating: "", tag_string: "post2", media_asset: media_asset)

        assert_redirected_to post1
        assert_equal("post1 post2", post1.reload.tag_string)
      end

      should "apply the rating from the tags" do
        @post = create_post!(rating: nil, tag_string: "rating:s")

        assert_redirected_to @post
        assert_equal("s", @post.rating)
        assert_equal("tagme", @post.tag_string)
      end

      should "apply the upvote:self metatag" do
        @user = create(:user)
        @post = create_post!(user: @user, tag_string: "test upvote:self")

        assert_redirected_to @post
        assert_equal("test", @post.reload.tag_string)
        assert_equal(true, @post.votes.positive.exists?(user: @user))
      end

      should "set the source" do
        @post = create_post!(source: "https://www.example.com")

        assert_redirected_to @post
        assert_equal("https://www.example.com", @post.source)
      end

      should "autoban the post when it is from a banned artist" do
        artist = create(:artist, is_banned: true)
        @post = create_post!(tag_string: artist.name)

        assert_equal(true, @post.is_banned?)
      end

      should "autoban the post if it is tagged paid_reward" do
        @post = create_post!(tag_string: "paid_reward")
        assert_equal(true, @post.is_banned?)
      end

      should "not create a post when the uploader is upload-limited" do
        @user = create(:user, upload_points: 0)

        @user.upload_limit.upload_slots.times do |n|
          assert_difference("Post.count", 1) do
            travel(n.hour) do
              create_post!(user: @user)
            end
          end
        end

        assert_no_difference("Post.count") do
          create_post!(user: @user)
        end
      end

      should "mark the post as pending for Member users" do
        @post = create_post!(user: create(:user), is_pending: false)
        assert_equal(true, @post.is_pending?)
        assert_equal("pending", @post.reload.status)
      end

      should "mark the post as active for users with unrestricted uploads" do
        @post = create_post!(user: create(:contributor_user))
        assert_equal(false, @post.is_pending?)
        assert_equal("active", @post.reload.status)
      end

      should "mark the post as pending for unres users who upload for approval via button" do
        @post = create_post!(user: create(:contributor_user), is_pending: true)
        assert_equal(true, @post.is_pending?)
        assert_equal("pending", @post.reload.status)
      end

      should "mark the post as pending for unres users who upload for approval with status:pending metatag" do
        @post = create_post!(user: create(:contributor_user), tag_string: "status:pending")
        assert_equal(true, @post.is_pending?)
        assert_equal("pending", @post.reload.status)
      end

      should "not mark the post as pending if status:pending is contained in a source" do
        @post = create_post!(user: create(:contributor_user), tag_string: 'source:"status:pending"')
        assert_equal(false, @post.is_pending?)
        assert_equal("active", @post.reload.status)
      end

      should "create a commentary record if the commentary is present" do
        assert_difference("ArtistCommentary.count", 1) do
          @post = create_post!(
            user: @user,
            artist_commentary: {
              original_title: "original title",
              original_description: "original desc",
              translated_title: "translated title",
              translated_description: "translated desc",
            },
          )
        end

        assert_equal(true, @post.artist_commentary.present?)
        assert_equal("original title", @post.artist_commentary.original_title)
        assert_equal("original desc", @post.artist_commentary.original_description)
        assert_equal("translated title", @post.artist_commentary.translated_title)
        assert_equal("translated desc", @post.artist_commentary.translated_description)
      end

      should "create a commentary record if a single commentary field is present" do
        assert_difference("ArtistCommentary.count", 1) do
          @post = create_post!(
            user: @user,
            artist_commentary: {
              original_title: "title",
            },
          )
        end

        assert_equal(true, @post.artist_commentary.present?)
        assert_equal("title", @post.artist_commentary.original_title)
        assert_equal("", @post.artist_commentary.original_description)
        assert_equal("", @post.artist_commentary.translated_title)
        assert_equal("", @post.artist_commentary.translated_description)
      end

      should "not create a commentary record if the commentary is blank" do
        assert_no_difference("ArtistCommentary.count") do
          @post = create_post!(
            user: @user,
            artist_commentary: {
              original_title: "",
              original_description: "",
              translated_title: "",
              translated_description: "",
            },
          )
        end

        assert_equal(false, @post.artist_commentary.present?)
      end

      should "set the source to the page URL when the image URL can't be converted to a page URL" do
        assert_post_source_equals("https://x.com/noizave/status/875768175136317440", "https://pbs.twimg.com/media/DCdZ_FhUIAAYKFN.jpg:orig", "https://twitter.com/noizave/status/875768175136317440")
      end

      should "not normalize source URLs to NFC form" do
        # ブ = U+30D5 U+3099 ('KATAKANA LETTER HU', 'COMBINING KATAKANA-HIRAGANA VOICED SOUND MARK')
        source = "https://tuyu-official.jp/wp/wp-content/uploads/2022/09/雨模様［サブスクジャケット］.jpeg"
        assert_post_source_equals(source, source)
      end

      context "when Danbooru.config.new_uploader_blocked_ai_tags is set" do
        setup do
          @user = create(:user)
          @media_asset = create(:media_asset)
          @media_asset.ai_tags.create!(tag: create(:tag, name: "touhou"), score: 90)
        end

        should "not create a post when the post is blocked" do
          Danbooru.config.stubs(:new_uploader_blocked_ai_tags).returns("touhou,>80%")

          assert_no_difference("Post.count") do
            create_post!(user: @user, media_asset: @media_asset)
          end
        end

        should "create a post when the post is not blocked" do
          Danbooru.config.stubs(:new_uploader_blocked_ai_tags).returns("touhou,>95%")

          assert_difference("Post.count", 1) do
            create_post!(user: @user, media_asset: @media_asset)
          end
        end
      end

      should "return 400 for an upload_media_asset_id param that is an array or hash" do
        asset = create(:upload_media_asset)

        post_auth posts_path, @user, params: { upload_media_asset_id: [asset.id] }
        assert_response 400

        post_auth posts_path, @user, params: { upload_media_asset_id: { a: asset.id }}
        assert_response 400
      end

      should "rate limit new posts by level and upload history" do
        create_post!(user: create(:contributor_user))
        assert_rate_limit("posts:create", per_minute: 6, burst: 40)

        member = create(:user)
        post = create_post!(user: member)
        assert_rate_limit("posts:create", per_minute: 0.5, burst: 15)

        travel(2.hours)
        create_post!(user: member)
        assert_rate_limit("posts:create", per_minute: 1, burst: 15)

        post.update!(is_pending: false)
        create_post!(user: member)
        assert_rate_limit("posts:create", per_minute: 2, burst: 30)
      end

      should "rate limit new posts for everyone when the next millionth post is close" do
        create(:post, id: 1_999_950)
        create_post!(user: create(:contributor_user))
        assert_rate_limit("posts:create", per_minute: 1, burst: 1)
      end

      should "allow posting the old file of a replaced post as a new post" do
        create_upload!("test/files/jpg/test.jpg", user: @user)
        post_auth posts_path, @user, params: { upload_media_asset_id: UploadMediaAsset.last.id, post: { rating: "g", tag_string: "tagme" }}
        original = Post.last
        old_md5 = original.md5
        file = Rack::Test::UploadedFile.new("test/files/png/test.png")
        post_auth post_replacements_path, create(:admin_user), params: { post_id: original.id, post_replacement: { replacement_file: file }}
        assert_not_equal(old_md5, original.reload.md5)

        create_upload!("test/files/jpg/test.jpg", user: @user)
        upload = Upload.last
        get_auth upload_path(upload), @user
        assert_response :success

        assert_difference("Post.count", 1) do
          post_auth posts_path, @user, params: { upload_media_asset_id: upload.upload_media_assets.sole.id, post: { rating: "g", tag_string: "tagme" }}
        end
        assert_equal(old_md5, Post.last.md5)
      end

      should "still create the post when it's autobanned and has the fav:me metatag" do
        user = create(:user)
        artist = create(:artist, is_banned: true)
        upload = create(:upload, uploader: user, media_asset_count: 1, status: "completed")
        asset = create(:upload_media_asset, upload: upload, media_asset: create(:media_asset))

        post_auth posts_path, user, params: { upload_media_asset_id: asset.id, post: { rating: "g", tag_string: "#{artist.name} fav:me upvote:me aaa" }}

        assert_redirected_to Post.last
        assert_equal(user, Post.last.uploader)
        assert_equal(true, Post.last.is_banned?)
        assert_equal([artist.name, "aaa"].sort, Post.last.tag_array.sort)
        assert_equal(0, Post.last.favorites.count)
      end

      context "with metatags" do
        setup do
          @uploader = create(:gold_user)
          upload = create(:upload, uploader: @uploader, media_asset_count: 1, status: "completed")
          @asset = create(:upload_media_asset, upload: upload, media_asset: build(:media_asset))
        end

        should "apply the metatags that need the new post's ID" do
          parent, child1, child2 = create_list(:post, 3)
          pool = as(@user) { create(:pool) }
          favgroup = create(:favorite_group, creator: @uploader)
          tags = "aaa rating:e parent:#{parent.id} child:#{child1.id},#{child2.id} pool:#{pool.id} newpool:Fresh favgroup:#{favgroup.id} newfavgroup:New fav:me upvote:self"

          assert_difference("Post.count", 1) do
            post_auth posts_path, @uploader, params: { upload_media_asset_id: @asset.id, post: { tag_string: tags }}
          end

          post = Post.last
          assert_redirected_to post
          assert_equal("aaa", post.tag_string)
          assert_equal(["e", parent.id], [post.rating, post.parent_id])
          assert_equal([child1.id, child2.id], post.children.map(&:id))
          assert_equal([true, true], [post.has_children?, parent.reload.has_children?])
          assert_equal([post.id], pool.reload.post_ids)
          assert_equal([post.id], Pool.find_by!(name: "Fresh").post_ids)
          assert_equal([post.id], favgroup.reload.post_ids)
          assert_equal([post.id], FavoriteGroup.find_by!(name: "New").post_ids)
          assert_equal([1, 1], [post.score, post.fav_count])
          assert_equal(1, post.versions.count)
        end

        should "not create the pool in newpool: when the upload fails" do
          assert_no_difference(["Post.count", "Pool.count"]) do
            post_auth posts_path, @uploader, params: { upload_media_asset_id: @asset.id, post: { rating: "g", tag_string: "aaa newpool:Failing_Pool parent:99999999" }}
          end

          assert_match(/Parent post does not exist/, response.body)
        end

        should "still add the post to IQDB and save its commentary when the tags have an upvote: metatag" do
          Danbooru.config.stubs(:iqdb_url).returns("http://localhost:5588")

          assert_enqueued_jobs(1, only: IqdbAddPostJob) do
            post_auth posts_path(format: :json), @uploader, params: {
              upload_media_asset_id: @asset.id,
              post: { rating: "s", tag_string: "aaa bbb upvote:me", artist_commentary: { original_title: "title", original_description: "description" }},
            }
          end

          assert_response :success
          post = Post.find(response.parsed_body["id"])
          assert_equal(["aaa bbb", 1], [post.tag_string, post.score])
          assert_equal("title", post.artist_commentary.original_title)
          assert_equal(1, post.versions.count)
        end
      end

      context "with blank or malformed params" do
        setup do
          @media_asset = create(:media_asset)
          @upload_media_asset = create(:upload_media_asset, upload: create(:upload, uploader: @user, media_asset_count: 1, status: "completed"), media_asset: @media_asset)
        end

        should "keep the original post's rating if a duplicate is uploaded with a blank one" do
          original = create(:post, rating: "s", tag_string: "aaa", media_asset: @media_asset)
          post_auth posts_path(format: :json), @user, params: { upload_media_asset_id: @upload_media_asset.id, post: { tag_string: "bbb", rating: "" }}, as: :json

          assert_equal("aaa bbb", original.reload.tag_string)
          assert_equal("s", original.rating)
        end

        should "show the upload page again when the rating is invalid" do
          upload_media_asset = create(:upload_media_asset, upload: create(:upload, uploader: @user, media_asset_count: 1, status: "completed"), media_asset: create(:media_asset), status: "active")
          post_auth posts_path, @user, params: { upload_media_asset_id: upload_media_asset.id, post: { rating: "x", tag_string: "aaa" }}
          assert_select "textarea[name='post[tag_string]']", text: "aaa"
        end

        should "return 403 when the commentary is a string" do
          assert_no_difference("Post.count") do
            post_auth posts_path(format: :json), @user, params: { upload_media_asset_id: @upload_media_asset.id, post: { rating: "s", tag_string: "aaa", artist_commentary: "a" }}
          end

          assert_response 403
        end

        should "not change the original post if a duplicate is uploaded with an array or hash for the tags" do
          original = create(:post, rating: "s", tag_string: "aaa", media_asset: @media_asset)

          post_auth posts_path, @user, params: { upload_media_asset_id: @upload_media_asset.id, post: { rating: "g", tag_string: ["bbb"] }}
          assert_response 403

          post_auth posts_path, @user, params: { upload_media_asset_id: @upload_media_asset.id, post: { rating: "g", tag_string: { a: "bbb" }}}
          assert_response 403

          assert_equal("aaa", original.reload.tag_string)
          assert_equal("s", original.rating)
        end
      end

      should "keep the parent ID in the form when it isn't a whole number" do
        upload = create(:completed_file_upload, uploader: @user)
        post_auth posts_path, @user, params: { upload_media_asset_id: upload.upload_media_assets.first.id, post: { rating: "q", tag_string: "tagme", parent_id: "123abc" }}

        assert_response :success
        assert_equal("Parent is not a valid post ID", flash[:notice])
        assert_equal("123abc", css_select("input[name='post[parent_id]']").first["value"])
      end

      should "keep the rating, source, parent, commentary, and approval checkbox when posting fails" do
        user = create(:contributor_user)
        parent = create(:post)
        upload = create(:completed_file_upload, uploader: user)
        source = "https://example.com/#{"a" * 1200}"

        assert_no_difference("Post.count") do
          post_auth posts_path, user, params: {
            upload_media_asset_id: upload.upload_media_assets.first.id,
            post: { rating: "q", tag_string: "tagme", source: source, parent_id: parent.id, is_pending: "1", artist_commentary: { original_title: "title", translated_description: "text" }},
          }
        end

        assert_response :success
        assert_equal("Source is too long (maximum is 1200 characters)", flash[:notice])
        assert_select "input[name='post[rating]'][checked]", count: 1
        assert_select "input[name='post[rating]'][value=q][checked]"
        assert_equal(source, css_select("input[name='post[source]']").first["value"])
        assert_equal(parent.id.to_s, css_select("input[name='post[parent_id]']").first["value"])
        assert_equal("title", css_select("input[name='post[artist_commentary][original_title]']").first["value"])
        assert_equal("text", css_select("textarea[name='post[artist_commentary][translated_description]']").text.strip)
        assert_select "input[type=checkbox][name='post[is_pending]'][checked]"
      end
    end

    context "update action" do
      should "redirect to the post on success" do
        put_auth post_path(@post), @user, params: { post: { tag_string: "bbb" }}
        assert_redirected_to post_path(@post)

        @post.reload
        assert_equal("bbb", @post.tag_string)
      end

      should "show a warning when the post can't be added to a pool" do
        pool = as(@user) { create(:pool, is_deleted: true) }
        put_auth post_path(@post), @user, params: { post: { tag_string: "bbb pool:#{pool.id}" }}

        assert_redirected_to post_path(@post)
        assert_equal("bbb", @post.reload.tag_string)
        assert_match(/Couldn't add post to pool ##{pool.id}: You can't add posts to a deleted pool/, flash[:notice])
      end

      should "add the post to pools and favgroups with special characters in their names" do
        pool1 = as(@user) { create(:pool, name: '\(^o^)/') }
        pool2 = as(@user) { create(:pool, name: "foo_(bar") }
        pool3 = as(@user) { create(:pool, name: "foo)_x") }
        pool4 = as(@user) { create(:pool, name: 'x"y"') }
        favgroup = create(:favorite_group, creator: @user, name: '\(^o^)/')

        put_auth post_path(@post), @user, params: { post: { tag_string: 'aaa pool:\(^o^)/ pool:foo_(bar pool:foo)_x pool:x"y" favgroup:\(^o^)/ zzz' }}

        assert_redirected_to post_path(@post)
        assert_equal("aaa zzz", @post.reload.tag_string)
        assert_equal([@post.id], pool1.reload.post_ids)
        assert_equal([@post.id], pool2.reload.post_ids)
        assert_equal([@post.id], pool3.reload.post_ids)
        assert_equal([@post.id], pool4.reload.post_ids)
        assert_equal([@post.id], favgroup.reload.post_ids)
      end

      should "not add the post to a pool or favgroup when the ID has extra characters after it" do
        pool = as(@user) { create(:pool) }
        favgroup = create(:favorite_group, creator: @user)
        put_auth post_path(@post), @user, params: { post: { tag_string: "aaaa pool:#{pool.id}abc favgroup:#{favgroup.id}abc" }}

        assert_redirected_to post_path(@post)
        assert_match(/Pool not found/, flash[:notice])
        assert_equal([], pool.reload.post_ids)
        assert_equal([], favgroup.reload.post_ids)
      end

      should "not overflow the session cookie when adding many new tags" do
        tags = 40.times.map { |i| "tag#{i}_#{"a" * 150}" }.join(" ")
        put_auth post_path(@post), @user, params: { post: { tag_string: "bbb #{tags}" }}
        assert_redirected_to post_path(@post)
      end

      should "not overflow the session cookie when adding a very long tag" do
        put_auth post_path(@post), @user, params: { post: { tag_string: "bbb #{"a" * 2000}" }}
        assert_redirected_to post_path(@post)
        assert_equal("bbb", @post.reload.tag_string)
      end

      should "return a 422 error if the update fails in the API" do
        put_auth post_path(@post, format: :json), @user, params: { post: { rating: "z" }}

        assert_response 422
        assert_equal(["must be G, S, Q, or E"], response.parsed_body.dig("errors", "rating"))
        assert_not_equal("z", @post.reload.rating)
      end

      should "not allow parent_id values that aren't post IDs" do
        parent = create(:post)
        put_auth post_path(@post, format: :json), @user, params: { post: { parent_id: "#{parent.id}abc" }}

        assert_response 422
        assert_equal(["is not a valid post ID"], response.parsed_body.dig("errors", "parent_id"))
        assert_nil(@post.reload.parent_id)
      end

      should "not ignore parent_id values that aren't post IDs in the edit form" do
        put_auth post_path(@post, format: :json), @user, params: { post: { parent_id: "#{create(:post).id}abc", old_parent_id: "" }}

        assert_response 422
        assert_equal(["is not a valid post ID"], response.parsed_body.dig("errors", "parent_id"))
      end

      should "not remove the parent when given a parent_id that's too long" do
        parent = create(:post)
        as(@user) { @post.update!(parent: parent) }
        put_auth post_path(@post, format: :json), @user, params: { post: { parent_id: "9" * 30 }}

        assert_response 422
        assert_equal(["is not a valid post ID"], response.parsed_body.dig("errors", "parent_id"))
        assert_equal(parent.id, @post.reload.parent_id)
      end

      should "ignore spaces around an unchanged parent_id in the edit form" do
        old_parent = create(:post)
        new_parent = create(:post)
        post = create(:post, parent: old_parent)
        as(create(:user)) { post.update!(parent: new_parent) }

        put_auth post_path(post), create(:user), params: { post: { parent_id: "#{old_parent.id} ", old_parent_id: old_parent.id }}
        assert_redirected_to post
        assert_equal(new_parent.id, post.reload.parent_id)
      end

      should "redraw the post preview with the size and show_votes params" do
        put_auth post_path(@post, format: :js), @user, xhr: true, params: { mode: "tag-script", size: 225, show_votes: true, post: { old_tag_string: "", tag_string: "bbb" }}

        assert_response :success
        assert_match(/post-preview-225/, response.body)
        assert_match(/post-preview-score/, response.body)
      end

      should "keep the post's other tags when a tag script is applied" do
        post = create(:post, tag_string: "aaa ccc")
        put_auth post_path(post, format: :js), create(:user), xhr: true, params: { mode: "tag-script", post: { old_tag_string: "", tag_string: "bbb -ccc" }}

        assert_response :success
        assert_equal("aaa bbb", post.reload.tag_string)
      end

      should "show an error when a tag script has an invalid parent: metatag" do
        put_auth post_path(@post, format: :js), @user, xhr: true, params: { mode: "tag-script", post: { old_tag_string: "", tag_string: "bbb parent:abc" }}

        assert_response :success
        assert_match(/Could not update parent \(parent:abc is not a valid post ID\)/, response.body)
        assert_no_match(/Alpine\.morph/, response.body)
        assert_equal("aaaa", @post.reload.tag_string)
      end

      should "escape HTML from the tag string in the error for a tag script" do
        user = create(:gold_user)
        post = as(user) { create(:post) }

        put_auth post_path(post, format: :js), user, params: { mode: "tag-script", post: { old_tag_string: "", tag_string: "parent:<b>x</b>" }}, xhr: true

        assert_response :success
        assert_match(/Post ##{post.id}: .*&lt;b&gt;x/, response.body)
        assert_no_match(/<b>x/, response.body)
      end

      should "ignore restricted params" do
        put_auth post_path(@post), @user, params: { post: { last_noted_at: 1.minute.ago }}
        assert_nil(@post.reload.last_noted_at)
      end

      should "not allow unprivileged users to update restricted posts" do
        as(@user) { @post.update!(is_banned: true) }
        put_auth post_path(@post), @user, params: { post: { tag_string: "blah" }}
        assert_response 403
        assert_not_equal("blah", @post.reload.tag_string)
      end

      should "not allow unprivileged users to swap a post with a restricted child post" do
        banned_child = create(:post, is_banned: true, parent: @post)

        put_auth post_path(@post, format: :json), @user, params: { post: { parent_id: banned_child.id }}

        assert_response 422
        assert_nil(@post.reload.parent_id)
        assert_equal(@post.id, banned_child.reload.parent_id)
      end

      should "allow approvers to swap a post with a restricted child post" do
        banned_child = create(:post, is_banned: true, parent: @post)

        put_auth post_path(@post, format: :json), create(:approver), params: { post: { parent_id: banned_child.id }}

        assert_response :success
        assert_equal(banned_child.id, @post.reload.parent_id)
        assert_nil(banned_child.reload.parent_id)
      end

      should_when_fixed "swap a post with its parent when the parent is tagged as its child (#7020)" do
        parent = as(@user) { create(:post) }
        child = as(@user) { create(:post, parent: parent) }
        put_auth post_path(child), @user, params: { post: { tag_string: "aaa child:#{parent.id}" }}

        assert_nil(child.reload.parent_id)
        assert_equal(child.id, parent.reload.parent_id)
      end

      should "not allow unprivileged users to change the parent of restricted posts with the child: metatag" do
        banned_post = create(:post, is_banned: true)
        banned_child = create(:post, is_banned: true, parent: @post)

        put_auth post_path(@post), @user, params: { post: { tag_string: "aaa child:#{banned_post.id}" }}
        assert_nil(banned_post.reload.parent_id)

        put_auth post_path(@post), @user, params: { post: { tag_string: "aaa -child:#{banned_child.id}" }}
        assert_equal(@post.id, banned_child.reload.parent_id)

        put_auth post_path(@post), @user, params: { post: { tag_string: "aaa child:none" }}
        assert_equal(@post.id, banned_child.reload.parent_id)
      end

      should "not allow unverified users to update posts" do
        put_auth post_path(@post), create(:restricted_user), params: { post: { tag_string: "blah" }}
        assert_response 403
        assert_not_equal("blah", @post.reload.tag_string)
      end

      should "not raise an exception on validation error" do
        put_auth post_path(@post), @user, params: { post: { parent_id: @post.id }}
        assert_redirected_to post_path(@post)

        assert_nil(@post.reload.parent_id)
      end

      context "when another edit is saved after the post is loaded" do
        setup do
          stale_post = Post.find(@post.id)
          Post.stubs(:find).with(@post.id.to_s).returns(stale_post)
          as(create(:user)) { @post.update!(tag_string: "aaaa bbbb", rating: "e") }
        end

        should "apply the edit on top of the other edit" do
          put_auth post_path(@post), @user, params: { post: { old_tag_string: "aaaa", tag_string: "aaaa cccc", old_rating: "q", rating: "q" }}

          assert_redirected_to post_path(@post)
          assert_equal("aaaa bbbb cccc", @post.reload.tag_string)
          assert_equal("e", @post.rating)
          assert_equal(1, Tag.find_by_name("bbbb").post_count)
        end

        should "remove the other edit's tags when the edit replaces the whole tag string" do
          put_auth post_path(@post, format: :json), @user, params: { post: { tag_string: "cccc" }}

          assert_response :success
          assert_equal("cccc", @post.reload.tag_string)
          assert_equal(0, Tag.find_by_name("bbbb").post_count)
        end
      end

      should "not allow unprivileged users to update a post that was banned after it was loaded" do
        stale_post = Post.find(@post.id)
        Post.stubs(:find).with(@post.id.to_s).returns(stale_post)
        @post.ban!(create(:approver))

        put_auth post_path(@post), @user, params: { post: { tag_string: "blah" }}

        assert_response 403
        assert_equal("aaaa", @post.reload.tag_string)
      end

      should "not create new tags when the edit fails validation" do
        put_auth post_path(@post), @user, params: { post: { tag_string: "aaaa cccc", rating: "z" }}

        assert_redirected_to post_path(@post)
        assert_equal("aaaa", @post.reload.tag_string)
        assert_nil(Tag.find_by_name("cccc"))
      end

      should "keep other people's changes when approving with status:active" do
        approver = create(:approver)
        post = as(@user) { create(:pending_post, tag_string: "aaa bbb", rating: "s", source: "https://example.com/a") }
        as(create(:user)) { post.update!(tag_string: "aaa bbb zzz", rating: "e", source: "https://example.com/b") }

        assert_difference("post.versions.count", 1) do
          put_auth post_path(post), approver, params: { post: { old_tag_string: "aaa bbb", tag_string: "aaa ccc status:active", old_rating: "s", rating: "s", old_source: "https://example.com/a", source: "https://example.com/a" }}
        end

        assert_redirected_to post
        assert_equal("aaa ccc zzz", post.reload.tag_string)
        assert_equal("e", post.rating)
        assert_equal("https://example.com/b", post.source)
        assert_equal(true, post.is_active?)
        assert_equal(approver, post.approver)
      end

      should "keep the other changes made in the same edit when approving with status:active" do
        approver = create(:approver)
        post = as(@user) { create(:pending_post, tag_string: "aaa bbb", rating: "g", source: "https://example.com/a") }
        put_auth post_path(post), approver, params: { post: { old_tag_string: "aaa bbb", tag_string: "aaa ccc status:active", old_rating: "g", rating: "s", old_source: "https://example.com/a", source: "https://example.com/b" }}

        assert_redirected_to post
        assert_equal(true, post.reload.is_active?)
        assert_equal(approver, post.approver)
        assert_equal(["aaa ccc", "s", "https://example.com/b"], [post.tag_string, post.rating, post.source])
      end

      should "keep a parent changed by someone else while the edit form was open" do
        old_parent = create(:post)
        new_parent = create(:post)
        post = create(:post, parent: old_parent)
        as(create(:user)) { post.update!(parent: new_parent) }

        put_auth post_path(post), create(:user), params: { post: { tag_string: "aaa", old_tag_string: "", parent_id: old_parent.id, old_parent_id: old_parent.id }}
        assert_redirected_to post
        assert_equal(new_parent.id, post.reload.parent_id)
        assert_includes(post.tag_array, "aaa")
      end

      should "let metatags override the unchanged fields in the edit form" do
        parent = create(:post)
        as(@user) { @post.update!(rating: "e", source: "https://example.com/1", parent: parent) }
        fields = { old_rating: "e", rating: "e", old_source: "https://example.com/1", source: "https://example.com/1", old_parent_id: parent.id, parent_id: parent.id }

        put_auth post_path(@post), @user, params: { post: { tag_string: "aaa source:none parent:none rating:s", **fields }}
        assert_redirected_to @post
        assert_equal(["s", "", nil], [@post.reload.rating, @post.source, @post.parent_id])

        fields = { old_rating: "s", rating: "s", old_source: "", source: "", old_parent_id: "", parent_id: "" }
        put_auth post_path(@post), @user, params: { post: { tag_string: "aaa rating:e source:https://example.com/2 parent:#{parent.id}", **fields }}
        assert_redirected_to @post
        assert_equal(["e", "https://example.com/2", parent.id], [@post.reload.rating, @post.source, @post.parent_id])
      end

      should "keep the score and votes consistent when favoriting and downvoting" do
        put_auth post_path(@post), @user, params: { post: { tag_string: "aaa downvote:self" }}
        assert_equal([-1, 0], [@post.reload.score, @post.fav_count])

        put_auth post_path(@post), @user, params: { post: { tag_string: "aaa fav:self" }}
        assert_equal([1, 1], [@post.reload.score, @post.fav_count])

        put_auth post_path(@post), @user, params: { post: { tag_string: "aaa downvote:self" }}
        assert_equal([-1, 1], [@post.reload.score, @post.fav_count])

        put_auth post_path(@post), @user, params: { post: { tag_string: "aaa -fav:self" }}
        assert_equal([-1, 0], [@post.reload.score, @post.fav_count])
        assert_equal([-1], @post.votes.active.map(&:score))
      end

      should "count favoriting and upvoting in the same edit as one vote" do
        user = create(:builder_user)
        post = create(:post, tag_string: "aaa")

        put_auth post_path(post), user, params: { post: { tag_string: "aaa fav:me upvote:me" }}

        assert_redirected_to post
        assert_equal([1, 1, 1], [post.reload.score, post.up_score, post.fav_count])
        assert_equal(1, post.votes.active.count)
      end

      should "not create new tags when an edit from the post index fails validation" do
        post = create(:post, tag_string: "aaaa")

        put_auth post_path(post, format: :js), create(:user), params: { post: { tag_string: "aaaa brand_new_tag parent:999999999" }}

        assert_response :success
        assert_equal("aaaa", post.reload.tag_string)
        assert_nil(Tag.find_by_name("brand_new_tag"))
      end

      should "return a 422 error for a blank rating" do
        post = create(:post, rating: "s")
        put_auth post_path(post, format: :json), @user, params: { post: { rating: "" }}, as: :json

        assert_response 422
        assert_equal(["not selected"], response.parsed_body.dig("errors", "rating"))
        assert_equal("s", post.reload.rating)
      end

      should "save a null source as empty and still show the post's pages" do
        post = create(:post, source: "https://www.example.com/foo.jpg")
        put_auth post_path(post, format: :json), @user, params: { post: { source: nil }}, as: :json

        assert_response :success
        assert_equal("", post.reload.source)

        get post_path(post)
        assert_response :success

        get post_path(post, format: :json)
        assert_response :success

        get post_versions_path(search: { post_id: post.id })
        assert_response :success
      end

      should "replace null tags with tagme and accept a null parent" do
        put_auth post_path(@post, format: :json), @user, params: { post: { parent_id: nil, tag_string: nil }}, as: :json

        assert_response :success
        assert_equal(["tagme", nil], [@post.reload.tag_string, @post.parent_id])
      end

      should "apply the other metatags when the favgroup doesn't exist or the user doesn't have permission" do
        post = create(:post, tag_string: "aaa")
        user = create(:gold_user)

        put_auth post_path(post), user, params: { post: { tag_string: "aaa favgroup:does_not_exist status:banned upvote:self" }}
        assert_equal([1], post.reload.votes.pluck(:score))
      end

      should "still save the edit when it adds a restricted tag and has the fav:me metatag" do
        user = create(:user)
        post = create(:post, tag_string: "aaa")

        stub_const(Post, :RESTRICTED_TAGS_REGEX, /(?:^| )restricted_tag(?:$| )/) do
          put_auth post_path(post), user, params: { post: { tag_string: "aaa bbb restricted_tag fav:me" }}
        end

        assert_response :redirect
        assert_equal("aaa bbb restricted_tag", post.reload.tag_string)
        assert_equal(0, post.favorites.count)
      end

      should "link to every tag in the notice when an edit creates a few new tags" do
        post = as(@user) { create(:post, tag_string: "tagme") }
        put_auth post_path(post), @user, params: { post: { tag_string: "tagme new_tag_1 new_tag_2" }}
        follow_redirect!

        assert_select "#notice a", text: "new_tag_1"
        assert_select "#notice a", text: "new_tag_2"
      end

      should "keep a tag when one of its aliases is added next to it" do
        create(:tag_alias, antecedent_name: "miku_h", consequent_name: "hatsune_miku")
        as(@user) { @post.update!(tag_string: "hatsune_miku solo") }

        put_auth post_path(@post), @user, params: { post: { old_tag_string: "hatsune_miku solo", tag_string: "solo hatsune_miku miku_h" }}

        assert_redirected_to @post
        assert_equal("hatsune_miku solo", @post.reload.tag_string)
      end

      should "remove a tag without creating a new one when it has a negated and capitalized category prefix" do
        builder = create(:builder_user)

        as(builder) { @post.update!(tag_string: "aaaa chen") }

        put_auth post_path(@post), builder, params: { post: { old_tag_string: "", tag_string: "-Char:Chen" }}

        assert_redirected_to @post
        assert_equal("aaaa", @post.reload.tag_string)
        assert_equal(false, Tag.exists?(name: "char:chen"))
      end

      should "add the post to a pool whose name starts with a quote" do
        post = as(@user) { create(:post, tag_string: "aaa bbb") }

        pool1 = as(@user) { create(:pool, name: "'Til_Dawn") }
        pool2 = as(@user) { create(:pool, name: "\"Oh\"_My") }
        put_auth post_path(post), @user, params: { post: { tag_string: "aaa bbb pool:\"'Til_Dawn\" pool:\"\\\"Oh\\\"_My\"" }}

        assert_redirected_to post
        assert_equal([post.id], pool1.reload.post_ids)
        assert_equal([post.id], pool2.reload.post_ids)
        assert_equal("aaa bbb", post.reload.tag_string)
      end

      should "show a warning for a newpool: metatag with a name of only digits" do
        put_auth post_path(@post), @user, params: { post: { tag_string: "aaa bbb newpool:2147483647" }}

        assert_redirected_to @post
        assert_match(/Couldn't create pool: .*digits/, flash[:notice])
        assert_equal(0, Pool.count)
      end

      should "show a warning for a search metatag that can't be used in edits" do
        post = as(@user) { create(:post, tag_string: "aaa bbb") }

        put_auth post_path(post), @user, params: { post: { tag_string: "aaa bbb score:5" }}

        assert_redirected_to post
        assert_match(/score:5/, flash[:notice])
        assert_equal("aaa bbb", post.reload.tag_string)
      end

      should "not add a tag that starts with the name of a search metatag" do
        post = create(:post, tag_string: "tagme")

        put_auth post_path(post), create(:user), params: { post: { tag_string: "tagme width:abc" }}

        assert_redirected_to post_path(post)
        assert_equal("tagme", post.reload.tag_string)
        assert_match(/'width:abc' cannot begin with 'width:'/, flash[:notice])
      end

      should "ignore a category prefix without a tag name, with a warning" do
        put_auth post_path(@post), @user, params: { post: { tag_string: "aaa art:" }}

        assert_redirected_to @post
        assert_equal("aaa", @post.reload.tag_string)
        assert_match(/Couldn't add tag: .*cannot be blank/, flash[:notice])
        assert_equal(false, Tag.exists?(name: ""))
      end

      context "with an ID too big for the database" do
        setup do
          @post = as(@user) { create(:post, tag_string: "aaa bbb") }
        end

        should "save the tags and show a warning for a pool" do
          put_auth post_path(@post), @user, params: { post: { tag_string: "aaa pool:99999999999999999999 zzz" }}

          assert_redirected_to @post
          assert_match(/Couldn't add post to pool: Pool not found/, flash[:notice])
          assert_equal("aaa zzz", @post.reload.tag_string)
        end

        should "show an error for a parent" do
          put_auth post_path(@post), @user, params: { post: { tag_string: "aaa parent:99999999999999999999" }}

          assert_redirected_to @post
          assert_match(/Parent is not a valid post ID/, flash[:notice])
          assert_equal(["aaa bbb", nil], [@post.reload.tag_string, @post.parent_id])
        end

        should "still save the other tags" do
          post = create(:post, tag_string: "aaa")
          user = create(:user, created_at: 2.weeks.ago)

          put_auth post_path(post, format: :json), user, params: { post: { tag_string: "aaa bbb pool:99999999999999999999 -pool:99999999999999999999" }}
          assert_response 200
          assert_equal("aaa bbb", post.reload.tag_string)

          put_auth post_path(post, format: :json), user, params: { post: { tag_string: "aaa bbb ccc favgroup:99999999999999999999 -favgroup:99999999999999999999" }}
          assert_response 200
          assert_equal("aaa bbb ccc", post.reload.tag_string)

          put_auth post_path(post, format: :json), user, params: { post: { tag_string: "aaa bbb ccc ddd child:99999999999999999999 -child:99999999999999999999" }}
          assert_response 200
          assert_equal("aaa bbb ccc ddd", post.reload.tag_string)
        end
      end

      should "add a tag with a quoted name and a category prefix" do
        put_auth post_path(@post), @user, params: { post: { tag_string: "aaa char:\"xx yy\"" }}

        assert_redirected_to @post
        assert_equal("aaa xx_yy", @post.reload.tag_string)
        assert_equal("Character", Tag.find_by!(name: "xx_yy").category_name)
      end

      should "return the new score after upvoting with a metatag" do
        put_auth post_path(@post, format: :json), @user, params: { post: { tag_string: "aaa upvote:me" }}

        assert_response :success
        assert_equal(1, response.parsed_body["score"])
        assert_equal(1, @post.reload.score)
      end

      should "save a DeviantArt image URL as the source when its token isn't valid JSON" do
        url = "https://api-da.wixmp.com/_api/download/file?downloadToken=e30.#{Base64.strict_encode64("{nope")}.x"
        post = as(@user) { create(:post) }
        put_auth post_path(post), @user, params: { post: { source: url }}

        assert_redirected_to post
        assert_match(/downloadToken=e30/, post.reload.source)
      end

      should "not let users add more tags to a post that's over the tag limit" do
        post = create(:post, tag_string: "aaa bbb ccc ddd", rating: "g")

        stub_const(Post, :MAX_TAG_COUNT, 3) do
          put_auth post_path(post), create(:user), params: { post: { tag_string: "aaa bbb ccc ddd eee" }}, as: :json
        end

        assert_response 422
        assert_equal(["Post cannot have more than 3 tags"], response.parsed_body.dig("errors", "base"))
        assert_equal("aaa bbb ccc ddd", post.reload.tag_string)
      end
    end

    context "destroy action" do
      setup do
        @approver = create(:approver)
      end

      should "delete the post" do
        delete_auth post_path(@post), @approver, params: { commit: "Delete", post: { reason: "test" }}

        assert_redirected_to @post
        assert_equal(true, @post.reload.is_deleted?)
        assert_equal("test", @post.flags.last.reason)
      end

      should "delete the post if the post is currently flagged" do
        create(:post_flag, post: @post, reason: "blah")
        delete_auth post_path(@post), @approver, params: { commit: "Delete", post: { reason: "test" }}

        assert_redirected_to @post
        assert_equal(true, @post.reload.is_deleted?)
        assert_equal("blah", @post.flags.first.reason)
        assert_equal("test", @post.flags.last.reason)
        assert_equal(2, @post.flags.count)
      end

      should "delete the post even if the deleter has flagged the post previously" do
        create(:post_flag, post: @post, creator: @approver, created_at: 7.days.ago, status: "rejected", reason: "blah")
        delete_auth post_path(@post), @approver, params: { commit: "Delete", post: { reason: "test" }}

        assert_redirected_to @post
        assert_equal(true, @post.reload.is_deleted?)
        assert_equal("blah", @post.flags.first.reason)
        assert_equal("test", @post.flags.last.reason)
        assert_equal(2, @post.flags.count)
      end

      should "not delete the post if the post is already deleted" do
        @post.update!(is_deleted: true)
        delete_auth post_path(@post), @approver, params: { commit: "Delete" }

        assert_response 403
        assert_equal(true, @post.reload.is_deleted?)
        assert_equal(0, @post.flags.count)
      end

      should "not delete the post if the user is unauthorized" do
        delete_auth post_path(@post), @user, params: { commit: "Delete" }

        assert_response 403
        assert_equal(false, @post.reload.is_deleted?)
        assert_equal(0, @post.flags.count)
      end

      should "not allow banned approvers to delete the post" do
        @banned_approver = create(:banned_user, level: User::Levels::APPROVER)
        delete_auth post_path(@post), @banned_approver, params: { commit: "Delete", post: { reason: "test" }}

        assert_response 403
        assert_equal(false, @post.reload.is_deleted?)
      end

      should "render the delete post dialog for an xhr request" do
        delete_auth post_path(@post), @approver, xhr: true

        assert_response :success
        assert_equal(false, @post.reload.is_deleted?)
      end

      should "not raise an exception and should show an error notice if the reason is blank" do
        delete_auth post_path(@post), @approver, xhr: true, params: { commit: "Delete", post: { reason: "" }}

        assert_response :success
        assert_equal(false, @post.reload.is_deleted?)
        assert_equal(0, @post.flags.count)
        assert_match(/Danbooru\.Utility\.error/, response.body)
      end

      should "show an error and leave a flagged post in the modqueue when the reason is too long" do
        flag = create(:post_flag, post: @post, reason: "blah")
        assert_equal(true, @post.reload.is_flagged?)
        delete_auth post_path(@post), @approver, params: { commit: "Delete", post: { reason: "x" * 200 }}

        assert_redirected_to @post
        assert_match(/too long/, flash[:notice])
        assert_equal([false, true], [@post.reload.is_deleted?, @post.is_flagged?])
        assert_equal("pending", flag.reload.status)
        assert_equal([flag], @post.flags.to_a)
      end

      should "return an error for a blank reason in the API" do
        post = create(:post)
        delete_auth post_path(post), create(:approver), params: { commit: "Delete", post: { reason: "" }}, as: :json

        assert_response 422
        assert_match(/blank/, response.parsed_body.dig("errors", "base").join)
        assert_equal(false, post.reload.is_deleted?)
        assert_equal(0, post.flags.count)
      end

      should "only update the parent's active children flag when deleting and undeleting its only child" do
        parent = create(:post)
        child = create(:post, parent: parent)
        assert_equal([true, true], [parent.reload.has_children?, parent.has_active_children?])

        delete_auth post_path(child), @approver, params: { commit: "Delete", post: { reason: "test" }}
        assert_equal(true, child.reload.is_deleted?)
        assert_equal([true, false], [parent.reload.has_children?, parent.has_active_children?])

        post_auth post_approvals_path(post_id: child.id, format: :js), @approver
        assert_equal(false, child.reload.is_deleted?)
        assert_equal([true, true], [parent.reload.has_children?, parent.has_active_children?])
      end
    end

    context "revert action" do
      setup do
        travel(2.hours)
        as(@user) { @post.update(tag_string: "zzz") }
      end

      should "restore the tags of the given version" do
        @version = @post.versions.first
        assert_equal("aaaa", @version.tags)
        put_auth revert_post_path(@post), @user, params: { version_id: @version.id }
        assert_redirected_to post_path(@post)
        @post.reload
        assert_equal("aaaa", @post.tag_string)
      end

      should "show an error if the old version is invalid" do
        version = @post.versions.first
        version.update_columns(source: "x" * 1201)

        put_auth revert_post_path(@post), @user, params: { version_id: version.id }
        assert_redirected_to @post
        assert_match(/Source is too long/, flash[:notice])
        assert_equal("zzz", @post.reload.tag_string)

        put_auth revert_post_path(@post), @user, params: { version_id: version.id, format: :js }
        assert_match(/Notice\.error\(.*Source is too long/, response.body)

        put_auth revert_post_path(@post), @user, params: { version_id: version.id, format: :json }
        assert_response 422
      end

      should "revert an edit saved after the post was loaded" do
        version = @post.versions.first
        stale_post = Post.find(@post.id)
        Post.stubs(:find).with(@post.id.to_s).returns(stale_post)
        as(create(:user)) { @post.update!(tag_string: "zzz bbbb") }

        put_auth revert_post_path(@post), @user, params: { version_id: version.id }

        assert_redirected_to post_path(@post)
        assert_equal("aaaa", @post.reload.tag_string)
        assert_equal(0, Tag.find_by_name("bbbb").post_count)
      end

      should "not allow reverting to a previous version of another post" do
        @post2 = as(@user) { create(:post, uploader_id: @user.id, tag_string: "herp") }

        put_auth revert_post_path(@post), @user, params: { version_id: @post2.versions.first.id }
        @post.reload
        assert_not_equal(@post.tag_string, @post2.tag_string)
        assert_response :missing
      end

      should "not reveal whether a version belongs to a post the user can't see" do
        @post2 = as(@user) { create(:post) }
        @post.update!(is_banned: true)

        put_auth revert_post_path(@post), create(:user), params: { version_id: @post2.versions.first.id }

        assert_response 403
      end

      should "return 400 for a version_id param that is an array or hash" do
        put_auth revert_post_path(@post), @user, params: { version_id: [@post.versions.first.id] }
        assert_response 400

        put_auth revert_post_path(@post), @user, params: { version_id: { a: @post.versions.first.id }}
        assert_response 400
      end

      should "keep the current rating when the version doesn't have one" do
        post = as(@user) { create(:post, tag_string: "aaa", rating: "s") }
        post.versions.first.update_columns(rating: nil) # rubocop:disable Rails/SkipsModelValidations
        travel(2.hours)
        as(create(:user)) { post.update!(tag_string: "bbb", rating: "q") }

        put_auth revert_post_path(post), @user, params: { version_id: post.versions.first.id }

        assert_redirected_to post
        assert_nil(flash[:notice])
        assert_equal("aaa", post.reload.tag_string)
        assert_equal("q", post.rating)
      end

      should "swap the posts when the version's parent is now its child" do
        post_a = as(@user) { create(:post) }
        post_b = as(@user) { create(:post, parent: post_a) }
        version = post_b.versions.first
        travel(2.hours)
        as(create(:user)) { post_b.update!(parent_id: nil) }
        as(create(:user)) { post_a.reload.update!(parent_id: post_b.id) }
        travel(2.hours)

        put_auth revert_post_path(post_b), @user, params: { version_id: version.id }

        assert_redirected_to post_b
        assert_nil(flash[:notice])
        assert_equal(post_a.id, post_b.reload.parent_id)
        assert_nil(post_a.reload.parent_id)
        assert_equal([true, false], [post_a.has_children, post_b.has_children])
        assert_equal([nil, post_b.id, nil], post_a.versions.map(&:parent_id))
        assert_equal(@user, post_a.versions.last.updater)
      end
    end

    context "copy_notes action" do
      should "return 400 for an other_post_id param that isn't a string or integer" do
        put_auth copy_notes_post_path(@src), @user, params: { other_post_id: [@dst.id] }, as: :json
        assert_response 400
      end

      setup do
        as(@user) do
          @src = create(:post, image_width: 100, image_height: 100, tag_string: "translated partially_translated", has_embedded_notes: true)
          @dst = create(:post, image_width: 200, image_height: 200, tag_string: "translation_request")
          create(:note, post: @src, x: 10, y: 10, width: 10, height: 10, body: "test")
          create(:note, post: @src, x: 10, y: 10, width: 10, height: 10, body: "deleted", is_active: false)
        end
      end

      should "copy notes and tags" do
        put_auth copy_notes_post_path(@src), @user, params: { other_post_id: @dst.id }
        assert_response :success

        assert_equal(1, @dst.reload.notes.active.length)
        assert_equal(true, @dst.has_embedded_notes)
        assert_equal("lowres partially_translated translated", @dst.tag_string)
      end

      should "copy notes from oldest to newest" do
        as(@user) do
          create(:note, post: @src, width: 10, height: 10, body: "second")
          @src.notes.active.first.update!(body: "first")
        end

        put_auth copy_notes_post_path(@src), @user, params: { other_post_id: @dst.id }

        assert_response :success
        assert_equal(["first", "second"], @dst.notes.order(:id).pluck(:body))
      end

      should "not copy any notes if they would make the post's notes too long in total" do
        as(@user) { create(:note, post: @src, width: 10, height: 10, body: "1234567") }

        stub_const(Note, :MAX_NOTES_LENGTH_PER_POST, 10) do
          put_auth copy_notes_post_path(@src), @user, params: { other_post_id: @dst.id }

          assert_response 400
          assert_equal("Couldn't copy notes: Post can't have more than 10 characters of notes in total", response.parsed_body["reason"])
          assert_equal(0, @dst.notes.count)
          assert_equal("lowres translation_request", @dst.reload.tag_string)
        end
      end

      should "start the version history of copied notes from version 1" do
        note = @src.notes.active.first
        as(create(:user)) { note.update!(body: "edited") }
        assert_equal(2, note.reload.version)

        put_auth copy_notes_post_path(@src), @user, params: { other_post_id: @dst.id }

        assert_response :success
        assert_equal(1, @dst.notes.sole.version)
        assert_equal([1], @dst.notes.sole.versions.pluck(:version))
      end

      should "keep an edit to the destination post saved after it was loaded" do
        stale_dst = Post.find(@dst.id)
        Post.stubs(:find).with(@src.id.to_s).returns(@src)
        Post.stubs(:find).with(@dst.id.to_s).returns(stale_dst)
        as(create(:user)) { @dst.update!(tag_string: "translation_request zzzz") }

        put_auth copy_notes_post_path(@src), @user, params: { other_post_id: @dst.id }

        assert_response :success
        assert_equal("lowres partially_translated translated zzzz", @dst.reload.tag_string)
        assert_equal(1, Tag.find_by_name("zzzz").post_count)
      end

      should "not copy notes to a post that was banned after it was loaded" do
        stale_dst = Post.find(@dst.id)
        Post.stubs(:find).with(@src.id.to_s).returns(@src)
        Post.stubs(:find).with(@dst.id.to_s).returns(stale_dst)
        @dst.ban!(create(:approver))

        put_auth copy_notes_post_path(@src), @user, params: { other_post_id: @dst.id }

        assert_response 403
        assert_equal(0, @dst.notes.count)
        assert_equal(false, @dst.reload.has_tag?("translated"))
      end

      should "not copy notes from a post to itself" do
        put_auth copy_notes_post_path(@src), @user, params: { other_post_id: @src.id }

        assert_response 400
        assert_equal("Source and destination posts are the same", response.parsed_body["reason"])
        assert_equal(1, @src.reload.notes.active.length)
      end

      should "not copy notes from a post without notes" do
        put_auth copy_notes_post_path(@dst), @user, params: { other_post_id: @src.id }

        assert_response 400
        assert_equal("Post has no notes", response.parsed_body["reason"])
        assert_equal("lowres partially_translated translated", @src.reload.tag_string)
      end

      should "copy notes from a banned post" do
        @src.update!(is_banned: true)
        put_auth copy_notes_post_path(@src), @user, params: { other_post_id: @dst.id }

        assert_response :success
        assert_equal(1, @dst.reload.notes.active.length)
      end

      should "rescale notes" do
        put_auth copy_notes_post_path(@src), @user, params: { other_post_id: @dst.id }
        assert_response :success

        note = @dst.notes.active.first
        assert_equal([20, 20, 20, 20], [note.x, note.y, note.width, note.height])
      end

      should "return an error when copying notes to a video" do
        video = create(:post, file_ext: "webm")
        put_auth copy_notes_post_path(@src), @user, params: { other_post_id: video.id }

        assert_response 400
        assert_equal("Couldn't copy notes: Post cannot have notes", response.parsed_body["reason"])
        assert_equal(0, video.notes.count)
      end

      should "not copy any notes if they would put the post over the max number of notes" do
        stub_const(Note, :MAX_NOTES_PER_POST, 2) do
          as(@user) { create(:note, post: @src, x: 20, y: 20, width: 10, height: 10, body: "test2") }
          as(@user) { create(:note, post: @dst, body: "existing") }

          put_auth copy_notes_post_path(@src), @user, params: { other_post_id: @dst.id }
        end

        assert_response 400
        assert_equal("Couldn't copy notes: Post can't have more than 2 notes", response.parsed_body["reason"])
        assert_equal(["existing"], @dst.notes.pluck(:body))
      end

      should "be rate limited" do
        freeze_time
        Danbooru.config.stubs(:rate_limits_enabled?).returns(true)
        login_as(@user)

        10.times do
          put copy_notes_post_path(@src), params: { other_post_id: @dst.id }
          assert_response :success
        end

        put copy_notes_post_path(@src), params: { other_post_id: @dst.id }
        assert_response 429
      end
    end

    context "mark_as_translated action" do
      should "mark the post as translated" do
        put_auth mark_as_translated_post_path(@post), @user, params: { post: { check_translation: false, partially_translated: false }}
        assert_redirected_to @post
        assert(@post.reload.has_tag?("translated"))
      end

      should "keep an edit saved after the post was loaded" do
        stale_post = Post.find(@post.id)
        Post.stubs(:find).with(@post.id.to_s).returns(stale_post)
        as(create(:user)) { @post.update!(tag_string: "#{@post.tag_string} zzzz") }

        put_auth mark_as_translated_post_path(@post), @user, params: { post: { check_translation: false, partially_translated: false }}

        assert_redirected_to @post
        assert(@post.reload.has_tag?("translated"))
        assert(@post.has_tag?("zzzz"))
        assert_equal(1, Tag.find_by_name("zzzz").post_count)
      end

      should "return 400 if the post param is missing" do
        put_auth mark_as_translated_post_path(@post), @user
        assert_response 400
      end

      should "keep the translation request when the translation needs more work" do
        as(@user) { @post.update!(tag_string: "translated") }

        put_auth mark_as_translated_post_path(@post), @user, params: { post: { check_translation: true, partially_translated: false }}
        assert_redirected_to @post
        assert_equal(%w[check_translation translation_request], @post.reload.tag_array & %w[check_translation partially_translated translated translation_request])

        put_auth mark_as_translated_post_path(@post), @user, params: { post: { check_translation: false, partially_translated: true }}
        assert_redirected_to @post
        assert_equal(%w[partially_translated translation_request], @post.reload.tag_array & %w[check_translation partially_translated translated translation_request])
      end

      should "return 400 if the post param doesn't have any translation options" do
        put_auth mark_as_translated_post_path(@post), @user, params: { post: { check_translation: ["1"] }}
        assert_response 400
        assert_not(@post.reload.has_tag?("translated"))
      end

      should "only change the tag for the option that was given" do
        as(@user) { @post.update!(tag_string: "check_translation partially_translated translation_request") }

        put_auth mark_as_translated_post_path(@post), @user, params: { post: { check_translation: "0" }}
        assert_redirected_to @post
        assert_equal("partially_translated translation_request", @post.reload.tag_string)
      end

      should "not update the post if the tags didn't change" do
        as(@user) { @post.update!(tag_string: "translated") }

        assert_no_changes -> { @post.reload.updated_at } do
          put_auth mark_as_translated_post_path(@post), @user, params: { post: { check_translation: "0", partially_translated: "0" }}
        end
      end
    end
  end
end
