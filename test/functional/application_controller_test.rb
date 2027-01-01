require "test_helper"

class ApplicationControllerTest < ActionDispatch::IntegrationTest
  context "The application controller" do
    should "handle a rack request without a remote ip" do
      env = Rack::MockRequest.env_for("/", "HTTP_HOST" => "test.host")
      env.delete("REMOTE_ADDR")

      status, = Rails.application.call(env)

      assert_equal(200, status)
    end

    should "isolate pages from other sites' windows and turn off unused browser features" do
      get posts_path

      assert_equal("same-origin", response.headers["Cross-Origin-Opener-Policy"])
      assert_includes(response.headers["Permissions-Policy"].split(", "), "camera=()")
    end

    should "return 406 Not Acceptable for a bad file extension" do
      get posts_path, params: { format: :jpg }
      assert_response 406

      get posts_path, params: { format: :blah }
      assert_response 406
    end

    should "return 406 Not Acceptable for an Accept header that isn't valid UTF-8" do
      get tags_path, headers: { "Accept" => "\xff".b }
      assert_response 406
    end

    should "return 400 Bad Request for a GET request with a body" do
      get root_path, headers: { "Content-Type": "application/x-www-form-urlencoded", "Accept": "application/json" }, env: { RAW_POST_DATA: "tags=touhou" }

      assert_response 400
      assert_equal("ApplicationController::RequestBodyNotAllowedError", response.parsed_body["error"])
      assert_equal("Request body not allowed for GET request", response.parsed_body["message"])
    end

    should "return 400 Bad Request for conflicting IP headers" do
      get posts_path(format: :json), headers: { "Client-IP": "1.1.1.1", "X-Forwarded-For": "2.2.2.2" }

      assert_response 400
      assert_equal("ActionDispatch::RemoteIp::IpSpoofAttackError", response.parsed_body["error"])
      assert_equal("The Client-IP, Forwarded, and X-Forwarded-For headers don't match", response.parsed_body["message"])
    end

    should "say that the IP headers don't match when reporting a CSP violation as HTML" do
      post "/csp_reports", params: "{}", headers: { "Content-Type": "application/csp-report", "Accept": "text/html", "Client-IP": "1.1.1.1", "X-Forwarded-For": "2.2.2.2" }

      assert_response 400
      assert_select "#page", count: 1
      assert_match(/The Client-IP, Forwarded, and X-Forwarded-For headers don&#39;t match/, response.body)
    end

    should "return 200 OK for a POST request overridden to be a GET request" do
      post root_path, headers: { "Content-Type": "application/x-www-form-urlencoded", "Accept": "application/json", "X-Http-Method-Override": "GET" }, env: { RAW_POST_DATA: "tags=touhou" }

      assert_response 200
    end

    should "keep the params in links for a POST request overridden to be a GET request" do
      create_list(:tag, 2)
      post tags_path, params: { limit: 1 }, headers: { "X-Http-Method-Override": "GET" }

      assert_response 200
      assert_select "a.paginator-next[href=?]", tags_path(limit: 1, page: 2)
    end

    should "update a record with a POST request overridden to be a PUT request" do
      user = create(:user)
      api_key = create(:api_key, user: user)
      post = create(:post, rating: "g")

      post post_path(post, format: :json, login: user.name, api_key: api_key.key), params: { _method: "PUT", post: { rating: "s" }}
      assert_response :success
      assert_equal("s", post.reload.rating)

      post post_path(post, format: :json, login: user.name, api_key: api_key.key), params: { post: { rating: "q" }}, headers: { "X-HTTP-Method-Override": "PUT" }
      assert_response :success
      assert_equal("q", post.reload.rating)
    end

    should "not treat a GET request as another method" do
      user = create(:user)
      api_key = create(:api_key, user: user)
      comment = create(:comment, creator: user)

      get comment_path(comment, format: :json, _method: "DELETE", login: user.name, api_key: api_key.key)
      assert_response :success
      assert_equal(comment.id, response.parsed_body["id"])
      assert_equal(false, comment.reload.is_deleted?)
    end

    should "return 422 for search params with the wrong type" do
      get artists_path(search: { is_deleted: "abc" }), as: :json
      assert_response 422

      get artists_path(search: { name: { x: 1 }}), as: :json
      assert_response 422
    end

    should "return 422 for an invalid regex in a search param" do
      get artist_commentaries_path(search: { original_description_regex: "[A-Za-z]![[:word:}]" }), as: :json
      assert_response 422
      assert_equal("Invalid regular expression: brackets [] not balanced", response.parsed_body["message"])
    end

    should "return 400 for a missing or invalid required param" do
      get_auth new_forum_post_path(post_id: ["1"], format: :json), create(:user)
      assert_response 400
      assert_equal("param is missing or the value is empty or invalid: post_id", response.parsed_body["message"])
    end

    should "return 422 for an array attribute that isn't a string or array" do
      user = create(:builder_user, created_at: 2.weeks.ago)
      pool = as(user) { create(:pool, post_ids: [create(:post).id]) }

      put_auth pool_path(pool), user, params: { pool: { post_ids: true }}, as: :json
      assert_response 422
      assert_equal("post_ids must be a string or an array", response.parsed_body["message"])
      assert_equal(1, pool.reload.post_ids.size)

      post_auth artists_path, user, params: { artist: { name: "test", other_names_string: 123 }}, as: :json
      assert_response 422
      assert_equal("other_names must be a string", response.parsed_body["message"])
    end

    should "return 422 for a number that is too large for the database" do
      Pool.stubs(:find).raises(ActiveModel::RangeError)

      get pool_path(1), as: :json
      assert_response 422
      assert_equal("Number is out of range.", response.parsed_body["message"])
    end

    should "not fail for an only param that isn't a string" do
      post_auth favorites_path, create(:user), params: { post_id: create(:post).id, only: true }, as: :json
      assert_response 201
    end

    should "ignore params with the same names as Rails URL options" do
      create(:post)

      get "/posts?_recall=x"
      assert_response :success

      get "/posts?use_route[]=x"
      assert_response :success

      get "/posts?controller=x&action=x"
      assert_response :success

      get "/posts?path_params[x]=1&user=x&password=x&only_path=false"
      assert_response :success
    end

    should "keep params with the same names as Rails URL options in links on the page" do
      create_list(:tag, 3)

      get "/tags?limit=1&user=x&password=y&path_params[z]=1&anchor=w"
      assert_response :success
      assert_select "a.paginator-next[href=?]", "/tags?anchor=w&limit=1&page=2&password=y&path_params%5Bz%5D=1&user=x"
    end

    should "keep the route's params in links on the page" do
      create_list(:tag, 3)

      get "/tags.html?limit=1&controller=x&action=x"
      assert_response :success
      assert_select "a.paginator-next[href=?]", "/tags.html?limit=1&page=2"
    end

    should "return 400 for a page or limit param that isn't a string or integer" do
      get posts_path(limit: ["1"]), as: :json
      assert_response 400

      get artists_path(limit: { a: 1 }), as: :json
      assert_response 400

      get autocomplete_index_path(limit: ["1"], search: { type: "tag_query", query: "a" }), as: :json
      assert_response 400

      get related_tag_path(limit: ["1"], search: { query: "a" }), as: :json
      assert_response 400

      get tags_path(page: ["1"]), as: :json
      assert_response 400

      post tags_path, params: { limit: true }, headers: { "X-Http-Method-Override": "GET" }, as: :json
      assert_response 400
      assert_equal("limit parameter must be a string or an integer", response.parsed_body["message"])

      post tags_path, params: { page: false }, headers: { "X-Http-Method-Override": "GET" }, as: :json
      assert_response 400

      post tags_path, params: { limit: 1.5 }, headers: { "X-Http-Method-Override": "GET" }, as: :json
      assert_response 400

      post tags_path, params: { limit: nil, page: nil }, headers: { "X-Http-Method-Override": "GET" }, as: :json
      assert_response 200

      post tags_path, params: { limit: 1, page: 1 }, headers: { "X-Http-Method-Override": "GET" }, as: :json
      assert_response 200
    end

    should "return 400 for model params that aren't a hash" do
      user = create(:user, created_at: 1.month.ago)

      post_auth comments_path, user, params: { comment: "x" }
      assert_response 400

      post_auth pools_path, user, params: { pool: ["x"] }, as: :json
      assert_response 400

      post_auth api_keys_path, user, params: { api_key: "x" }, as: :json, reauthenticate: true
      assert_response 400

      put_auth create_or_update_artist_commentaries_path, user, params: { artist_commentary: "x" }, as: :json
      assert_response 400

      post_auth post_disapprovals_path, create(:approver), params: { post_disapproval: ["x"] }, as: :json
      assert_response 400

      post dmca_path, params: { dmca_request: "x" }
      assert_response 400

      post_auth upgrade_upgrade_codes_path, user, params: { upgrade_code: "x" }, as: :json
      assert_response 400
    end

    should "title pages after the controller and action by default" do
      user = create(:user)
      tag = create(:tag)

      get tags_path
      assert_select "title", text: "Tags | #{Danbooru.config.app_name}"

      get media_asset_path(create(:media_asset))
      assert_select "title", text: "Media Asset | #{Danbooru.config.app_name}"

      get_auth new_forum_topic_path, user
      assert_select "title", text: "New Forum Topic | #{Danbooru.config.app_name}"

      get_auth edit_tag_path(tag), user
      assert_select "title", text: "Edit Tag | #{Danbooru.config.app_name}"

      get search_post_versions_path
      assert_select "title", text: "Search Post Versions | #{Danbooru.config.app_name}"
    end

    should "leave the limit and the first page number out of the canonical URL" do
      Danbooru.config.stubs(:canonical_url).returns("https://example.com")

      get tags_path(page: 1, limit: 5)
      assert_equal("https://example.com/tags", css_select("link[rel=canonical]").first["href"])

      get tags_path(page: 2, limit: 5)
      assert_equal("https://example.com/tags?page=2", css_select("link[rel=canonical]").first["href"])
    end

    should "keep the limit when searching from a page with a limit" do
      get tags_path(limit: 5)
      assert_select "form.search-form input[type=hidden][name=limit][value='5']"
    end

    context "for parameters containing null bytes" do
      should "return 400 for GET requests" do
        get posts_path(tags: "a\0b"), as: :json
        assert_response 400

        get tags_path(search: { name: "a\0" }), as: :json
        assert_response 400

        get tags_path(search: { name: ["a", "b\0"] }), as: :json
        assert_response 400

        get posts_path("a\0b" => "c"), as: :json
        assert_response 400
      end

      should "return 400 for POST requests" do
        post_auth comments_path, create(:user), params: { comment: { post_id: create(:post).id, body: "a\0b" }}, as: :json
        assert_response 400
      end

      should "return 400 for API key parameters" do
        get posts_path(login: "a\0b", api_key: "x"), as: :json
        assert_response 400
      end

      should "return 401 for basic auth credentials" do
        get posts_path, headers: { Authorization: ActionController::HttpAuthentication::Basic.encode_credentials("a\0b", "x") }, as: :json
        assert_response 401
      end
    end

    context "for a param name that isn't valid UTF-8" do
      setup do
        # Filter params like in production. Otherwise the filter is only set once another test loads an encrypted model.
        @filter = Rails.application.env_config["action_dispatch.parameter_filter"]
        Rails.application.env_config["action_dispatch.parameter_filter"] = [:password]
      end

      teardown do
        Rails.application.env_config["action_dispatch.parameter_filter"] = @filter
      end

      should "return 400 in a query string" do
        get "/posts.json?%FF=1"
        assert_response 400
      end

      should "return 400 in a urlencoded form" do
        post "/wiki_pages.json", params: "wiki_page[title]=test&%FF=1"
        assert_response 400
      end
    end

    should "return 401 for basic auth credentials that aren't valid UTF-8" do
      get posts_path, headers: { Authorization: ActionController::HttpAuthentication::Basic.encode_credentials("a\xFF", "x") }, as: :json
      assert_response 401
    end

    should "return 401 for a basic auth API key that isn't valid UTF-8" do
      user = create(:user)
      get profile_path, headers: { Authorization: ActionController::HttpAuthentication::Basic.encode_credentials(user.name, "\xFF") }, as: :json
      assert_response 401
    end

    should "not fail for the only param on pages without a model when there are no results" do
      get autocomplete_index_path(search: { type: "tag_query", query: "zzzznonexistent" }, only: "id"), as: :json
      assert_response :success
    end

    should "return 422 for an oversized param on a GET request" do
      get posts_path(foo: "a" * (ApplicationController::MAX_GET_PARAMETER_LENGTH + 1)), as: :json

      assert_response 422
      assert_equal("ApplicationController::ParamTooLongError", response.parsed_body["error"])
    end

    should "return 422 for an oversized param on a POST request overridden to GET" do
      post posts_path(format: :json), params: { _method: "GET", foo: "a" * (ApplicationController::MAX_GET_PARAMETER_LENGTH + 1) }

      assert_response 422
      assert_equal("ApplicationController::ParamTooLongError", response.parsed_body["error"])
    end

    should "not restrict parameter size for normal POST requests" do
      post_auth wiki_pages_path, create(:user), params: { wiki_page: attributes_for(:wiki_page, body: "a" * (ApplicationController::MAX_GET_PARAMETER_LENGTH + 1)) }

      assert_redirected_to wiki_page_path(WikiPage.last)
    end

    should "treat a JSON body that isn't an object like a request without params" do
      post comments_path(format: :json), params: "null", headers: { "Content-Type" => "application/json" }
      assert_response 403

      post comments_path(format: :json), params: '"x"', headers: { "Content-Type" => "application/json" }
      assert_response 403

      post comments_path(format: :json), params: "1", headers: { "Content-Type" => "application/json" }
      assert_response 403

      post comments_path(format: :json), params: "[1]", headers: { "Content-Type" => "application/json" }
      assert_response 403
    end

    context "on a request with an unparseable JSON body" do
      setup do
        @user = create(:user)
        @api_key = create(:api_key, user: @user)
        @headers = { HTTP_AUTHORIZATION: "Basic #{::Base64.strict_encode64("#{@user.name}:#{@api_key.key}")}" }
        @env = { "CONTENT_TYPE" => "application/json", "HTTP_ACCEPT" => "*/*" }
      end

      should "return 400 Bad Request in JSON for a .json URL" do
        post posts_path(format: :json), params: "tags=touhou&_method=get", headers: @headers, env: @env

        assert_response 400
        assert_equal("ActionDispatch::Http::Parameters::ParseError", response.parsed_body["error"])
      end

      should "return 400 Bad Request in JSON for a .json URL for an anonymous user" do
        post posts_path(format: :json), params: "tags=touhou&_method=get", env: @env

        assert_response 400
        assert_equal("ActionDispatch::Http::Parameters::ParseError", response.parsed_body["error"])
      end

      should "return 400 Bad Request in HTML for an HTML URL" do
        post posts_path, params: "tags=touhou&_method=get", headers: @headers, env: @env

        assert_response 400
        assert_match(/Error occurred while parsing request parameters/, response.body)
      end

      should "return 400 Bad Request in HTML for an HTML URL with URL params on an anonymous_only page" do
        post csp_reports_path(foo: 1), params: "not json", env: @env

        assert_response 400
        assert_match(/Error occurred while parsing request parameters/, response.body)
      end

      should "return 400 Bad Request for a blank body or a NaN value" do
        post comments_path(format: :json), params: " ", headers: { "Content-Type" => "application/json" }
        assert_response 400

        post comments_path(format: :json), params: '{"a":NaN}', headers: { "Content-Type" => "application/json" }
        assert_response 400
      end

      should "return 400 Bad Request for a param name that isn't valid UTF-8" do
        # Filter params like in production. Otherwise the filter is only set once another test loads an encrypted model.
        filter = Rails.application.env_config["action_dispatch.parameter_filter"]
        Rails.application.env_config["action_dispatch.parameter_filter"] = [:password]

        assert_no_difference("WikiPage.count") do
          post wiki_pages_path(format: :json), params: %({"wiki_page": {"title": "test", "body": "test", "\xFF": 1}}).b, headers: @headers, env: @env
        end

        assert_response 400
        assert_equal("ActionDispatch::Http::Parameters::ParseError", response.parsed_body["error"])
      ensure
        Rails.application.env_config["action_dispatch.parameter_filter"] = filter
      end
    end

    context "on a HEAD request" do
      should "return the same status and headers as GET for a JSON page" do
        create(:tag)

        get tags_path(format: :json)
        assert_response 200
        etag = response.headers["ETag"]

        head tags_path(format: :json)
        assert_response 200
        assert_equal("application/json", response.media_type)
        assert_equal(etag, response.headers["ETag"])
        assert_empty(response.body)
      end

      should "return the same status and headers as GET for an XML page" do
        create(:tag)

        get tags_path(format: :xml)
        assert_response 200
        etag = response.headers["ETag"]

        head tags_path(format: :xml)
        assert_response 200
        assert_equal("application/xml", response.media_type)
        assert_equal(etag, response.headers["ETag"])
        assert_empty(response.body)
      end

      should "return 406 Not Acceptable for a page without an HTML template" do
        head forum_post_vote_path(create(:forum_post_vote))

        assert_response 406
        assert_nil(response.location)
        assert_empty(response.body)
      end

      should "return the same status as GET for show pages, redirects, and errors" do
        note = as(create(:user)) { create(:note) }
        head note_path(note, format: :json)
        assert_response 200

        head upload_path(create(:upload), format: :json)
        assert_response 403

        head note_path(id: 0, format: :json)
        assert_response 404

        version = create(:tag_version)
        head tag_version_path(version)
        assert_redirected_to tag_versions_path(search: { id: version.id })
      end
    end

    should "return 404 Not Found for an unsupported method on the root path" do
      post root_path
      assert_response 404

      put root_path
      assert_response 404

      patch root_path
      assert_response 404

      delete root_path
      assert_response 404
    end

    context "for a multipart form" do
      setup do
        @user = create(:user)
        login_as(@user)
      end

      should "treat fields as UTF-8 regardless of their charset" do
        post wiki_pages_path, headers: { "Content-Type": "multipart/form-data; boundary=xyz" }, params: multipart_body("wiki_page[title]" => ["text/plain; charset=UTF-16LE", "abcd"], "wiki_page[body]" => ["text/plain; charset=Shift_JIS", "あ"])

        assert_redirected_to wiki_page_path(WikiPage.last)
        assert_equal("abcd", WikiPage.last.title)
        assert_equal("あ", WikiPage.last.body)
        assert_equal(Encoding::UTF_8, WikiPage.last.body.encoding)
      end

      should "return 400 for fields that aren't valid UTF-8" do
        assert_no_difference("WikiPage.count") do
          post wiki_pages_path(format: :json), headers: { "Content-Type": "multipart/form-data; boundary=xyz" }, params: multipart_body("wiki_page[title]" => ["text/plain", "test"], "wiki_page[body]" => ["text/plain; charset=Shift_JIS", "あ".encode("Shift_JIS")])
        end

        assert_response 400
      end

      should "return 400 for fields containing a NUL byte" do
        assert_no_difference("WikiPage.count") do
          post wiki_pages_path(format: :json), headers: { "Content-Type": "multipart/form-data; boundary=xyz" }, params: multipart_body("wiki_page[title]" => ["text/plain", "test"], "wiki_page[body]" => ["text/plain", "a\0b"])
        end

        assert_response 400
      end
    end

    context "on a RecordNotFound error" do
      should "return 404 Not Found even with a bad file extension" do
        get post_path("bad.json")
        assert_response 404

        get post_path("bad.jpg")
        assert_response 404

        get post_path("bad.blah")
        assert_response 404
      end
    end

    context "on a PaginationError" do
      should "only suggest upgrading to users below Gold" do
        get_auth posts_path(page: 999_999_999), create(:user)
        assert_response 410
        assert_select "p", text: /to go beyond page 1000/
        assert_select "a[href='#{new_user_upgrade_path}']", text: "upgrade your account"

        get_auth posts_path(page: 999_999_999), create(:gold_user)
        assert_response 410
        assert_select "p", text: /Try narrowing your search terms\./
        assert_select "a[href='#{new_user_upgrade_path}']", text: "upgrade your account", count: 0
      end

      should "return 410 Gone even with a bad file extension" do
        get posts_path(page: 999_999_999), as: :json
        assert_response 410

        get posts_path(page: 999_999_999), as: :jpg
        assert_response 410

        get posts_path(page: 999_999_999), as: :blah
        assert_response 410
      end
    end

    context "on a search with too many tags" do
      should "suggest signing up to anonymous users and upgrading to members" do
        get posts_path(tags: "a b c")
        assert_response 422
        assert_select "a[href='#{new_user_path}']", text: "Sign up"

        get_auth posts_path(tags: "a b c d"), create(:user)
        assert_response 422
        assert_select "a[href='#{new_user_path}']", text: "Sign up", count: 0
        assert_select "a[href='#{new_user_upgrade_path}']", text: "Upgrade your account"
      end
    end

    context "on an unexpected error" do
      setup do
        User.stubs(:find).raises(NoMethodError.new("pwned"))
        @user = create(:user)
      end

      should "not return the error message in the HTML response" do
        get user_path(@user)

        assert_response 500
        assert_match(/NoMethodError/, response.body.to_s)
        assert_no_match(/pwned/, response.body.to_s)
      end

      should "not return the error message in the JSON response" do
        get user_path(@user, format: :json)

        assert_response 500
        assert_match(/NoMethodError/, response.body.to_s)
        assert_no_match(/pwned/, response.body.to_s)
      end

      should "not return the error message in the XML response" do
        get user_path(@user, format: :xml)

        assert_response 500
        assert_match(/NoMethodError/, response.body.to_s)
        assert_no_match(/pwned/, response.body.to_s)
      end

      should "not return the error message in the JS response" do
        get user_path(@user, format: :js)

        assert_response 500
        assert_match(/NoMethodError/, response.body.to_s)
        assert_no_match(/pwned/, response.body.to_s)
      end

      should "render the error page when DANBOORU_DEBUG_MODE is false" do
        Danbooru.config.stubs(:debug_mode).returns("false")
        get user_path(@user)

        assert_response 500
        assert_match(/NoMethodError/, response.body.to_s)
      end
    end

    should "escape HTML in the error notice for .js requests" do
      get tags_path(format: :js, search: { id: "x<b>'y" }), xhr: true

      assert_response 422
      assert_match(/Danbooru\.Notice\.error\(".*&lt;b&gt;.*"\);/, response.body)
      assert_not_includes(response.body, "<b>")
    end

    should "return valid XML when the error message contains control characters" do
      get tags_path(format: :xml, search: { id: "a\u0001b" })

      assert_response 422
      assert_equal("application/xml", response.media_type)
      assert_match(/not a valid integer/, Nokogiri::XML(response.body, &:strict).xpath("/result/message").text)
    end

    context "when the database is down" do
      should "return a 503 error" do
        without_database { get post_path(1) }
        assert_response 503
        assert_select "p", text: /The database is unavailable\. Try again later\./

        without_database { get post_path(1, format: :json) }
        assert_response 503
        assert_equal("The database is unavailable. Try again later.", response.parsed_body["message"])
      end
    end

    context "on a cross-origin request for a .js response" do
      setup do
        login_as(create(:user))
        ActionController::Base.allow_forgery_protection = true
      end

      teardown do
        ActionController::Base.allow_forgery_protection = false
      end

      should "return a 403 error without rendering the Javascript" do
        get new_comment_path(format: :js)

        assert_response 403
        assert_equal("text/html", response.media_type)
        assert_match(/requested protected JavaScript/, response.body)
        assert_no_match(/Danbooru\.Notice/, response.body)
      end

      should "not cache the error response when the page would have been publicly cached" do
        get related_tag_path(format: :js, query: "touhou")

        assert_response 403
        assert_equal("text/html", response.media_type)
        assert_no_match(/public|max-age/, response.headers["Cache-Control"].to_s)
      end

      should "allow same-origin xhr requests" do
        get new_comment_path(format: :js), xhr: true

        assert_response :success
      end
    end

    context "when 2FA is required for approvers" do
      setup do
        Danbooru.config.stubs(:require_2fa_for_approvers?).returns(true)
      end

      should "redirect approvers without 2FA to the 2FA setup page" do
        @user = create(:approver_user)
        login_as(@user)

        get posts_path
        assert_redirected_to edit_user_totp_path(@user)

        put user_path(@user), params: { user: { comment_threshold: -5 }}
        assert_redirected_to edit_user_totp_path(@user)
        assert_not_equal(-5, @user.reload.comment_threshold)
      end

      should "redirect admins without 2FA to the 2FA setup page" do
        @user = create(:admin_user)

        get_auth posts_path, @user

        assert_redirected_to edit_user_totp_path(@user)
      end

      should "return 403 for non-HTML requests by approvers without 2FA" do
        login_as(create(:approver_user))

        get posts_path(format: :json)
        assert_response 403
        assert_match(/two-factor authentication/, response.parsed_body["message"])

        get posts_path(format: :xml)
        assert_response 403
      end

      should "return 403 for API keys of approvers without 2FA" do
        @user = create(:approver_user)
        @api_key = create(:api_key, user: @user)

        get profile_path(format: :json), params: { login: @user.name, api_key: @api_key.key }

        assert_response 403
      end

      should "let approvers without 2FA confirm their password, enable 2FA, and then use the site" do
        @user = create(:approver_user, password: "password")
        login_as(@user)

        get edit_user_totp_path(@user)
        assert_redirected_to confirm_password_session_path(url: edit_user_totp_path(@user))

        follow_redirect!
        assert_response :success
        assert_select ".notice-error", text: /2FA Required/
        assert_select ".notice-error a[href='#{logout_path}']"

        post reauthenticate_session_path, params: { session: { password: "password", url: edit_user_totp_path(@user) }}
        assert_redirected_to edit_user_totp_path(@user)

        follow_redirect!
        assert_response :success
        assert_select ".notice-error", text: /2FA Required/

        @totp = TOTP.new(username: @user.name)
        put user_totp_path(@user), params: { totp: { signed_secret: @totp.signed_secret, verification_code: @totp.code }}
        assert_redirected_to user_backup_codes_path(@user, continue: true)

        follow_redirect!
        assert_response :success
        assert_select ".notice-error", text: /2FA Required/, count: 0
      end

      should "not affect approvers with 2FA" do
        get_auth posts_path, create(:approver_user, :with_2fa)

        assert_response :success
      end

      should "not affect users below approver" do
        get_auth posts_path, create(:contributor_user)

        assert_response :success
      end
    end

    should "not redirect approvers without 2FA when 2FA isn't required" do
      get_auth posts_path, create(:approver_user)

      assert_response :success
    end

    context "when an action sets a long flash notice" do
      should "truncate the notice so it fits in the session cookie" do
        user = create(:user)
        ActiveModel::Errors.any_instance.stubs(:full_messages).returns(["x" * 5000])

        delete_auth user_path(user), user, params: { user: { password: "wrong" }}, reauthenticate: true

        assert_redirected_to deactivate_user_path(user)
        assert_equal("#{"x" * 497}...", flash[:notice])
      end

      should "truncate a notice made of characters that are escaped in JSON so it fits in the session cookie" do
        user = create(:user)
        ActiveModel::Errors.any_instance.stubs(:full_messages).returns(["<" * 5000])

        delete_auth user_path(user), user, params: { user: { password: "wrong" }}, reauthenticate: true

        assert_redirected_to deactivate_user_path(user)
        assert(flash[:notice].start_with?("<<<"))
        assert(flash[:notice].end_with?("..."))
      end

      should "truncate a notice made of multibyte characters so it fits in the session cookie" do
        user = create(:user)
        ActiveModel::Errors.any_instance.stubs(:full_messages).returns(["😀" * 5000])
        delete_auth user_path(user), user, params: { user: { password: "wrong" }}, reauthenticate: true
        assert_redirected_to deactivate_user_path(user)
        assert(flash[:notice].start_with?("😀😀😀"))
        assert(flash[:notice].end_with?("..."))
      end

      should "truncate a notice set by respond_with so it fits in the session cookie" do
        saved_search = create(:saved_search)
        errors = ActiveModel::Errors.new(saved_search)
        errors.add(:base, "<" * 5000)
        SavedSearch.any_instance.stubs(:errors).returns(errors)
        delete_auth saved_search_path(saved_search), saved_search.user
        assert_response :redirect
        assert(flash[:notice].start_with?("<<<"))
        assert(flash[:notice].end_with?("..."))
      end

      should "truncate a notice set by a before_action that halts the request" do
        user = build(:user, name: "foo__bar")
        user.save!(validate: false)
        Danbooru.config.stubs(:app_name).returns("<" * 5000)
        get_auth posts_path, user
        assert_redirected_to change_name_user_path(user)
        assert(flash[:notice].start_with?("You must change your username"))
        assert(flash[:notice].end_with?("..."))
      end

      should "not split emoji made of several characters when truncating a notice" do
        user = create(:user)
        ActiveModel::Errors.any_instance.stubs(:full_messages).returns(["👨‍👩‍👧" * 1000])

        delete_auth user_path(user), user, params: { user: { password: "wrong" }}, reauthenticate: true

        assert_redirected_to deactivate_user_path(user)
        assert_equal("#{"👨‍👩‍👧" * 27}...", flash[:notice])
      end

      should "not split a character from its accents when truncating a notice" do
        user = create(:user)
        ActiveModel::Errors.any_instance.stubs(:full_messages).returns(["xe#{"\u0301" * 5000}"])

        delete_auth user_path(user), user, params: { user: { password: "wrong" }}, reauthenticate: true

        assert_redirected_to deactivate_user_path(user)
        assert_equal("x...", flash[:notice])
      end

      should "not split emoji made of several characters when truncating a notice shown on a rendered page" do
        ActiveModel::Errors.any_instance.stubs(:full_messages).returns(["👨‍👩‍👧" * 1000])

        post_auth wiki_pages_path, create(:user), params: { wiki_page: { title: "" }}

        assert_response :success
        assert_equal("#{"👨‍👩‍👧" * 27}...", flash[:notice])
      end

      should "truncate a notice in a JS response before it's converted to HTML" do
        ActiveModel::Errors.any_instance.stubs(:full_messages).returns(["<" * 5000])
        comment = as(create(:user)) { create(:comment) }
        post_auth moderation_reports_path, create(:user), params: { moderation_report: { model_type: "Comment", model_id: comment.id, reason: "" }}, xhr: true

        assert_js_notice(:error, "#{"<" * 497}...")
      end
    end

    context "when a user has an invalid username" do
      should "redirect to the name change page" do
        @user = build(:user, name: "foo__bar")
        @user.save!(validate: false)

        get_auth posts_path, @user
        assert_redirected_to change_name_user_path(@user)
      end
    end

    should "unban a user on their next visit after their ban expires" do
      user = create(:user)
      create(:ban, user: user, duration: 3.days)
      get_auth posts_path, user
      assert_response :success
      assert_select "#ban-notice", count: 1

      travel_to(4.days.from_now)
      assert_equal(true, user.reload.is_banned?)
      get_auth posts_path, user

      assert_response :success
      assert_select "#ban-notice", count: 0
      assert_equal(false, user.reload.is_banned?)
    end

    context "on api authentication" do
      setup do
        @user = create(:user, password: "password")
        @api_key = create(:api_key, user: @user)

        ActionController::Base.allow_forgery_protection = true
      end

      teardown do
        ActionController::Base.allow_forgery_protection = false
      end

      context "using http basic auth" do
        should "succeed for api key matches" do
          basic_auth_string = "Basic #{::Base64.encode64("#{@user.name}:#{@api_key.key}")}"
          get profile_path, as: :json, headers: { HTTP_AUTHORIZATION: basic_auth_string }

          assert_response :success
          assert_equal(@user.id, response.parsed_body["id"])
          assert_equal(1, @api_key.reload.uses)
          assert_not_nil(@api_key.reload.last_used_at)
        end

        should "succeed when the user has multiple api keys" do
          @api_key2 = create(:api_key, user: @user)
          basic_auth_string = "Basic #{::Base64.encode64("#{@user.name}:#{@api_key2.key}")}"
          get profile_path, as: :json, headers: { HTTP_AUTHORIZATION: basic_auth_string }

          assert_response :success
          assert_equal(@user.id, response.parsed_body["id"])
          assert_equal(1, @api_key2.reload.uses)
          assert_not_nil(@api_key2.reload.last_used_at)
        end

        should "fail when the request has a logged in session cookie" do
          ActionController::Base.allow_forgery_protection = false
          login_as(@user)
          basic_auth_string = "Basic #{::Base64.encode64("#{@user.name}:#{@api_key.key}")}"
          get profile_path, as: :json, headers: { HTTP_AUTHORIZATION: basic_auth_string }

          assert_response 401
          assert_equal(0, @api_key.reload.uses)
        end

        should "fail for HTML requests" do
          basic_auth_string = "Basic #{::Base64.encode64("#{@user.name}:#{@api_key.key}")}"
          get settings_path, headers: { HTTP_AUTHORIZATION: basic_auth_string }

          assert_response 401
          assert_equal(0, @api_key.reload.uses)
        end

        should "fail for api key mismatches" do
          basic_auth_string = "Basic #{::Base64.encode64("#{@user.name}:badpassword")}"
          get profile_path, as: :json, headers: { HTTP_AUTHORIZATION: basic_auth_string }
          assert_response 401
        end

        should "fail for a deleted user" do
          @user.update!(is_deleted: true)
          basic_auth_string = "Basic #{::Base64.encode64("#{@user.name}:#{@api_key.key}")}"
          get profile_path, as: :json, headers: { HTTP_AUTHORIZATION: basic_auth_string }

          assert_response 401
        end

        should "succeed for non-GET requests without a CSRF token" do
          assert_changes -> { @user.reload.enable_safe_mode }, from: false, to: true do
            basic_auth_string = "Basic #{::Base64.encode64("#{@user.name}:#{@api_key.key}")}"
            put user_path(@user), headers: { HTTP_AUTHORIZATION: basic_auth_string }, params: { user: { enable_safe_mode: "true" }}, as: :json
            assert_response :success
          end
        end

        should "return a 401 error when the Accept header is an unknown type" do
          authorization = "Basic #{::Base64.strict_encode64("#{@user.name}:#{@api_key.key}")}"

          get posts_path, headers: { Authorization: authorization, Accept: "application/json" }
          assert_response :success
          assert_equal(1, @api_key.reload.uses)

          get posts_path, headers: { Authorization: authorization, Accept: "application/foo" }
          assert_response 401
          assert_match(/API keys can only be used in JSON, XML, or Atom requests/, response.body)
          assert_equal(1, @api_key.reload.uses)
        end
      end

      context "using the api_key parameter" do
        should "succeed for api key matches" do
          get profile_path(login: @user.name, api_key: @api_key.key), as: :json

          assert_response :success
          assert_equal(@user.id, response.parsed_body["id"])
          assert_equal(1, @api_key.reload.uses)
          assert_not_nil(@api_key.reload.last_used_at)
        end

        should "succeed when the user has multiple api keys" do
          @api_key2 = create(:api_key, user: @user)
          get profile_path(login: @user.name, api_key: @api_key2.key), as: :json

          assert_response :success
          assert_equal(@user.id, response.parsed_body["id"])
          assert_equal(1, @api_key2.reload.uses)
          assert_not_nil(@api_key2.reload.last_used_at)
        end

        should "update the use count and last used time on every use" do
          travel_to(Time.zone.parse("2026-01-10 00:00:00"))
          get profile_path(login: @user.name, api_key: @api_key.key), as: :json

          assert_equal(1, @api_key.reload.uses)
          assert_equal(Time.zone.parse("2026-01-10 00:00:00"), @api_key.last_used_at)

          travel 1.second
          get profile_path(login: @user.name, api_key: @api_key.key), as: :json

          assert_equal(2, @api_key.reload.uses)
          assert_equal(Time.zone.parse("2026-01-10 00:00:01"), @api_key.last_used_at)
        end

        should "not change the key's updated_at when it's used" do
          assert_no_changes -> { @api_key.reload.updated_at } do
            travel 1.minute
            get profile_path(login: @user.name, api_key: @api_key.key), as: :json

            assert_equal(1, @api_key.reload.uses)
          end
        end

        should "update the last IP address when it changes" do
          get profile_path(login: @user.name, api_key: @api_key.key), as: :json

          ActionDispatch::Request.any_instance.stubs(:remote_ip).returns("1.2.3.4")
          get profile_path(login: @user.name, api_key: @api_key.key), as: :json

          assert_equal("1.2.3.4", @api_key.reload.last_ip_address.to_s)
        end

        should "fail when the request has a logged in session cookie" do
          ActionController::Base.allow_forgery_protection = false
          login_as(create(:user))
          get profile_path(login: @user.name, api_key: @api_key.key), as: :json

          assert_response 401
          assert_equal(0, @api_key.reload.uses)
        end

        should "succeed when the request has a logged out session cookie" do
          ActionController::Base.allow_forgery_protection = false
          login_as(@user)
          delete session_path
          get profile_path(login: @user.name, api_key: @api_key.key), as: :json

          assert_response :success
          assert_equal(@user.id, response.parsed_body["id"])
        end

        should "fail for HTML requests" do
          get settings_path, params: { login: @user.name, api_key: @api_key.key }
          assert_response 401

          get settings_path(format: :js), params: { login: @user.name, api_key: @api_key.key }
          assert_response 401

          assert_equal(0, @api_key.reload.uses)
        end

        should "fail for api key mismatches" do
          get profile_path(login: @user.name), as: :json
          assert_response 401

          get profile_path(api_key: @api_key.key), as: :json
          assert_response 401

          get profile_path(login: @user.name, api_key: "bad"), as: :json
          assert_response 401
        end

        should "fail for a login or API key that isn't a string" do
          get profile_path(login: @user.name, api_key: [@api_key.key]), as: :json
          assert_response 401

          get profile_path(login: [@user.name], api_key: @api_key.key), as: :json
          assert_response 401

          get profile_path(login: @user.name, api_key: { a: @api_key.key }), as: :json
          assert_response 401
        end

        should "fail for a blank API key" do
          get profile_path(login: ""), as: :json
          assert_response 401

          get profile_path(api_key: ""), as: :json
          assert_response 401
        end

        should "fail for a deleted user" do
          @user.update!(is_deleted: true)
          get profile_path(login: @user.name, api_key: @api_key.key), as: :json

          assert_response 401
        end

        should "fail for the system user" do
          Danbooru.config.stubs(:system_user).returns(@user.name)
          get profile_path(login: @user.name, api_key: @api_key.key), as: :json

          assert_response 401
          assert_equal(0, @api_key.reload.uses)
        end

        should "succeed for non-GET requests without a CSRF token" do
          assert_changes -> { @user.reload.enable_safe_mode }, from: false, to: true do
            put user_path(@user, login: @user.name, api_key: @api_key.key), params: { user: { enable_safe_mode: "true" }}, as: :json
            assert_response :success
          end
        end
      end

      context "for an API key with restrictions" do
        should "restrict requests to the permitted IP addresses" do
          @api_key = create(:api_key, permitted_ip_addresses: ["1.2.3.4", "2.0.0.1/24", "2600::1/64"])

          ActionDispatch::Request.any_instance.stubs(:remote_ip).returns("1.2.3.4")
          get posts_path(login: @api_key.user.name, api_key: @api_key.key), as: :json
          assert_response :success

          ActionDispatch::Request.any_instance.stubs(:remote_ip).returns("2.0.0.42")
          get posts_path(login: @api_key.user.name, api_key: @api_key.key), as: :json
          assert_response :success

          ActionDispatch::Request.any_instance.stubs(:remote_ip).returns("2600::1234:0:0:1")
          get posts_path(login: @api_key.user.name, api_key: @api_key.key), as: :json
          assert_response :success

          ActionDispatch::Request.any_instance.stubs(:remote_ip).returns("127.0.0.2")
          get posts_path(login: @api_key.user.name, api_key: @api_key.key), as: :json
          assert_response 403

          ActionDispatch::Request.any_instance.stubs(:remote_ip).returns("2.0.1.0")
          get posts_path(login: @api_key.user.name, api_key: @api_key.key), as: :json
          assert_response 403

          ActionDispatch::Request.any_instance.stubs(:remote_ip).returns("2600:dead:beef::1")
          get posts_path(login: @api_key.user.name, api_key: @api_key.key), as: :json
          assert_response 403

          assert_equal(6, @api_key.reload.uses)
          assert_equal("2600:dead:beef::1", @api_key.reload.last_ip_address.to_s)
          assert_not_nil(@api_key.reload.last_used_at)
        end

        should "not allow moderator API keys without IP restrictions to be used" do
          user = create(:user)
          @api_key = create(:api_key, user: user)
          user.update!(level: User::Levels::MODERATOR)

          get posts_path(login: user.name, api_key: @api_key.key), as: :json
          assert_response 403
        end

        should "allow moderator API keys with IP restrictions to be used from the permitted IPs" do
          @api_key = create(:api_key, user: create(:moderator_user), permitted_ip_addresses: ["1.2.3.4"])

          ActionDispatch::Request.any_instance.stubs(:remote_ip).returns("1.2.3.4")
          get posts_path(login: @api_key.user.name, api_key: @api_key.key), as: :json
          assert_response :success
        end

        should "restrict requests to the permitted endpoints" do
          @post = create(:post)
          @api_key = create(:api_key, permissions: ["posts:index", "posts:show"])

          get posts_path(login: @api_key.user.name, api_key: @api_key.key), as: :json
          assert_response :success

          get post_path(@post, login: @api_key.user.name, api_key: @api_key.key), as: :json
          assert_response :success

          get tags_path(login: @api_key.user.name, api_key: @api_key.key), as: :json
          assert_response 403

          put post_path(@post, login: @api_key.user.name, api_key: @api_key.key), params: { post: { rating: "s" }}, as: :json
          assert_response 403

          assert_equal(4, @api_key.reload.uses)
          assert_equal("127.0.0.1", @api_key.reload.last_ip_address.to_s)
          assert_not_nil(@api_key.reload.last_used_at)
        end
      end

      context "with cookie-based authentication" do
        should "not allow non-GET requests without a CSRF token" do
          # get the csrf token from the login page so we can login
          get new_session_path
          assert_response :success
          token = css_select("form input[name=authenticity_token]").first["value"]

          # login
          post session_path, params: { authenticity_token: token, session: { name: @user.name, password: "password" }}
          assert_redirected_to root_path

          # try to submit a form with cookies but without the csrf token
          put user_path(@user), headers: { HTTP_COOKIE: headers["Set-Cookie"] }, params: { user: { enable_safe_mode: "true" }}
          assert_response 403
          assert_equal("Error: Can't verify CSRF token authenticity.", css_select("p").first.content)
          assert_equal(false, @user.reload.enable_safe_mode)
        end
      end
    end

    context "when the session cookie domain is set" do
      setup do
        Danbooru.config.stubs(:session_cookie_domain).returns("example.com")
      end

      should "delete the host-only session cookie if the request has duplicate session cookies" do
        get posts_path, headers: { HTTP_COOKIE: "_danbooru2_session=a; _danbooru2_session=b" }

        assert_response :success
        deleted_cookies = Array(response.headers["Set-Cookie"]).grep(/\A_danbooru2_session=;/)
        assert_equal(1, deleted_cookies.size)
        assert_match(%r{\A_danbooru2_session=; path=/; max-age=0; expires=Thu, 01 Jan 1970 00:00:00 GMT\z}, deleted_cookies.first)
      end

      should "not delete the session cookie if the request has a single session cookie" do
        get posts_path, headers: { HTTP_COOKIE: "_danbooru2_session=a" }

        assert_response :success
        assert_empty(Array(response.headers["Set-Cookie"]).grep(/max-age=0/))
      end
    end

    context "on session cookie authentication" do
      setup do
        @user = create(:user, password: "password")
        login_as(@user)
      end

      should "log the user in" do
        get profile_path

        assert_response :success
      end

      should "fail for a deleted user" do
        @user.update!(is_deleted: true)

        get profile_path

        assert_redirected_to login_path(url: "/profile")
        assert_nil(session[:user_id])
        assert_equal(true, @user.user_events.exists?(category: :logout))
      end

      should "fail for the system user" do
        Danbooru.config.stubs(:system_user).returns(@user.name)

        get profile_path

        assert_redirected_to login_path(url: "/profile")
        assert_nil(session[:user_id])
        assert_equal(true, @user.user_events.exists?(category: :logout))
      end

      should "fail for a session that was logged out" do
        @user.login_sessions.last.update!(status: :logged_out)

        get profile_path

        assert_redirected_to login_path(url: "/profile")
        assert_nil(session[:user_id])
        assert_nil(session[:login_id])
      end

      should "fail for a session that was revoked" do
        @user.login_sessions.last.revoke!

        get profile_path

        assert_redirected_to login_path(url: "/profile")
        assert_nil(session[:user_id])
        assert_nil(session[:login_id])
        assert_equal(false, @user.user_events.logout.exists?)
        assert_equal(true, @user.login_sessions.last.revoked?)
      end

      should "fail for a session belonging to a different user" do
        @user.login_sessions.last.update!(user: create(:user))

        get profile_path

        assert_redirected_to login_path(url: "/profile")
        assert_nil(session[:user_id])
        assert_nil(session[:login_id])
      end
    end

    context "from a fully IP banned address" do
      setup do
        @ip_ban = create(:ip_ban, category: :full, ip_addr: "1.2.3.4")
        @post = create(:post)
      end

      should "block write requests from members" do
        post_auth favorites_path(post_id: @post.id), create(:user), as: :json, headers: { REMOTE_ADDR: "1.2.3.4" }

        assert_response 403
        assert_equal(0, @post.reload.fav_count)
        assert_equal(1, @ip_ban.reload.hit_count)
      end

      should "not block read requests" do
        get post_path(@post), headers: { REMOTE_ADDR: "1.2.3.4" }
        assert_response 200

        head post_path(@post), headers: { REMOTE_ADDR: "1.2.3.4" }
        assert_response 200
        assert_equal(0, @ip_ban.reload.hit_count)
      end

      should "not block write requests from moderators" do
        post_auth favorites_path(post_id: @post.id), create(:moderator_user), as: :json, headers: { REMOTE_ADDR: "1.2.3.4" }

        assert_response :success
        assert_equal(1, @post.reload.fav_count)
        assert_equal(0, @ip_ban.reload.hit_count)
      end
    end

    context "accessing an unauthorized page" do
      should "render the access denied page" do
        get news_updates_path

        assert_response 403
        assert_select "h1", /Access Denied/
      end

      should "render a json response for json requests" do
        get news_updates_path(format: :json)

        assert_response 403
        assert_equal "application/json", response.media_type
        assert_equal "Access denied", response.parsed_body["message"]
      end
    end

    context "when the URL contains reserved url_for options" do
      setup do
        @user = create(:user)
        as(@user) { create(:wiki_page) }
        create_list(:tag, 3)
        @query = "protocol=javascript&host=%250aalert(1)%252f%252f&script_name=javascript:alert(1)%2f%2f&port=1337"
      end

      should "not let them change the URLs of links on the page" do
        ["/tags?limit=1&#{@query}", "/wiki_page_versions?search[title]=x&#{@query}", "/posts?#{@query}", "/post_versions?#{@query}"].each do |path|
          get_auth path, @user

          assert_response :success
          hrefs = css_select("a[href], link[rel=canonical]").pluck("href")
          # The params are harmless in the query string, but not in the rest of the URL.
          assert_empty(hrefs.map { |href| href.split("?").first.to_s }.grep(/alert|1337/), "#{path} contains an unsafe link")
        end
      end

      should "not let them change the redirect URL when removing blank search params" do
        get "/tags?search[name]=&#{@query}"

        assert_response :redirect
        assert_match(%r{\Ahttp://www\.example\.com/tags\?}, response.location)
      end

      should "keep params named like URL options in the query string when removing blank search params" do
        get "/tags?search[name_matches]=&host=evil.com&protocol=javascript&script_name=/x&only_path=false"
        assert_response :redirect

        uri = Addressable::URI.parse(response.location)
        assert_equal("http://www.example.com/tags", uri.omit(:query).to_s)
        assert_equal({ "host" => "evil.com", "protocol" => "javascript", "script_name" => "/x", "only_path" => "false" }, uri.query_values)
      end
    end

    context "when the api limit is exceeded" do
      should "fail with a 429 error" do
        user = create(:user)
        post = create(:post, rating: "s")
        Danbooru.config.stubs(:rate_limits_enabled?).returns(true)
        create(:rate_limit, action: "posts:update", key: user.cache_key, limited: true)

        put_auth post_path(post), user, params: { post: { rating: "e" }}

        assert_response 429
        assert_equal("s", post.reload.rating)
      end
    end

    context "the per-session rate limit" do
      setup do
        Danbooru.config.stubs(:rate_limits_enabled?).returns(true)
      end

      should "not be used for requests without a session cookie" do
        post session_path, params: { session: { name: "nobody", password: "wrong" }}

        assert_equal(["ip/127.0.0.1"], JSON.parse(response.headers["X-Rate-Limit"])["limits"].keys)
        assert_equal(false, RateLimit.where_like(:key, "session/*").exists?)
      end

      should "not be used for requests with an invalid session cookie" do
        post session_path, params: { session: { name: "nobody", password: "wrong" }}, headers: { "Cookie" => "#{Danbooru.config.session_cookie_name}=garbage" }

        assert_equal(["ip/127.0.0.1"], JSON.parse(response.headers["X-Rate-Limit"])["limits"].keys)
        assert_equal(false, RateLimit.where_like(:key, "session/*").exists?)
      end

      should "be used for requests with a session cookie" do
        post session_path, params: { session: { name: "nobody", password: "wrong" }}
        post session_path, params: { session: { name: "nobody", password: "wrong" }}

        assert_equal(["ip/127.0.0.1", "session/#{session.id}"], JSON.parse(response.headers["X-Rate-Limit"])["limits"].keys.sort)
      end
    end

    context "the Content-Security-Policy header" do
      should "allow image and Reportbooru servers with Unicode hostnames" do
        Danbooru.config.stubs(:storage_manager).returns(StorageManager::Local.new(base_url: "https://例え.jp/data", base_dir: "/nonexistent"))
        Danbooru.config.stubs(:reportbooru_server).returns("https://レポート.jp")
        get privacy_policy_path

        assert_response :success
        assert_match(%r{img-src [^;]*https://xn--r8jz45g\.jp}, response.headers["Content-Security-Policy"])
        assert_match(%r{connect-src [^;]*https://xn--fdkyb3b9c\.jp}, response.headers["Content-Security-Policy"])
      end
    end
  end

  context "requires_reauthentication?" do
    should "return true only for the actions listed in `requires_reauthentication only:`" do
      controller = Class.new(ApplicationController) { requires_reauthentication only: [:edit, :update] }

      assert_equal(true, controller.requires_reauthentication?("edit"))
      assert_equal(true, controller.requires_reauthentication?(:update))
      assert_equal(false, controller.requires_reauthentication?("show"))
    end

    should "accept a single action for `only:`" do
      controller = Class.new(ApplicationController) { requires_reauthentication only: :edit }

      assert_equal(true, controller.requires_reauthentication?("edit"))
      assert_equal(false, controller.requires_reauthentication?("show"))
    end

    should "return true for every action when `requires_reauthentication` has no `only:`" do
      controller = Class.new(ApplicationController) { requires_reauthentication }

      assert_equal(true, controller.requires_reauthentication?("index"))
      assert_equal(true, controller.requires_reauthentication?("create"))
    end

    should "add to the parent controller's actions without changing the parent" do
      parent = Class.new(ApplicationController) { requires_reauthentication only: [:edit] }
      child = Class.new(parent) { requires_reauthentication only: [:destroy] }

      assert_equal(true, child.requires_reauthentication?("edit"))
      assert_equal(true, child.requires_reauthentication?("destroy"))
      assert_equal(false, parent.requires_reauthentication?("destroy"))
      assert_equal(false, ApplicationController.requires_reauthentication?("edit"))
    end

    should "be set with the `requires_reauthentication` macro in every controller that requires reauthentication" do
      Rails.application.eager_load!

      ApplicationController.descendants.each do |controller|
        actions = controller._process_action_callbacks.select { |callback| callback.filter == :requires_reauthentication }
        assert_equal(actions.present?, controller.reauthenticated_actions.present?, "#{controller.name} must use `requires_reauthentication` instead of `before_action :requires_reauthentication`")
      end
    end
  end

  context "all index methods" do
    should "support searching by the id attribute" do
      tags = create_list(:tag, 2, post_count: 42)
      get tags_path(format: :json, search: { id: tags.first.id })

      assert_response :success
      assert_equal(1, response.parsed_body.size)
      assert_equal(tags.first.id, response.parsed_body.first.fetch("id"))
    end

    should "work for searches by an age or date that's too large for the database" do
      tag = create(:tag)

      get tags_path(search: { created_at: ">99999y" }), as: :json
      assert_response :success
      assert_equal([], response.parsed_body)

      get tags_path(search: { created_at: "<99999y" }), as: :json
      assert_response :success
      assert_equal([tag.id], response.parsed_body.pluck("id"))

      get tags_path(search: { created_at_gt: "999999-01-01" }), as: :json
      assert_response :success
      assert_equal([], response.parsed_body)

      get tags_path(search: { created_at_lt: "999999-01-01" }), as: :json
      assert_response :success
      assert_equal([tag.id], response.parsed_body.pluck("id"))
    end

    should "support ordering by search[order]=custom" do
      tags = create_list(:tag, 2, post_count: 42)
      get tags_path(search: { id: "#{tags[0].id},#{tags[1].id}", order: "custom" }), as: :json

      assert_response :success
      assert_equal(tags.pluck(:id), response.parsed_body.pluck("id"))
    end

    should "ignore IDs that are too large in a search[order]=custom search" do
      tags = create_list(:tag, 2, post_count: 42)
      get tags_path(format: :json, search: { id: "#{tags[0].id},99999999999999999999,#{tags[1].id}", order: "custom" })

      assert_response :success
      assert_equal(tags.pluck(:id), response.parsed_body.pluck("id"))
    end

    should "support ordering by search[order]=custom when the IDs have spaces after the commas" do
      tag1 = create(:tag)
      tag2 = create(:tag)
      tag3 = create(:tag)

      get tags_path(search: { id: "#{tag3.id}, #{tag1.id}, #{tag2.id}", order: "custom" }), as: :json
      assert_equal([tag3.id, tag1.id, tag2.id], response.parsed_body.pluck("id"))
    end

    should "return nothing if the search[order]=custom param isn't accompanied by search[id]" do
      create_list(:tag, 2, post_count: 42)
      get tags_path(search: { order: "custom" }), as: :json

      assert_response :success
      assert_equal(0, response.parsed_body.size)
    end

    should "return nothing if the search[order]=custom param isn't accompanied by a valid search[id]" do
      create_list(:tag, 2, post_count: 42)
      get tags_path(search: { id: ">1", order: "custom" }), as: :json

      assert_response :success
      assert_equal(0, response.parsed_body.size)
    end

    should "work if the search[order]=custom param is used with a single id" do
      tags = create_list(:tag, 2, post_count: 42)
      get tags_path(search: { id: tags[0].id, order: "custom" }), as: :json

      assert_response :success
      assert_equal([tags[0].id], response.parsed_body.pluck("id"))
    end

    should "remove blank `search` params from the URL" do
      get tags_path(search: { name: "touhou", blah: "" }), as: :json

      assert_redirected_to tags_path(search: { name: "touhou" })
    end

    should "not remove `search` params that are false in a JSON request body" do
      tag = create(:tag, is_deprecated: false)
      deprecated_tag = create(:tag, is_deprecated: true)

      get tags_path, params: { search: { is_deprecated: false }}, as: :json
      assert_response :success
      assert_equal([tag.id], response.parsed_body.pluck("id"))

      wiki_page = create(:wiki_page, title: tag.name)
      create(:wiki_page, title: deprecated_tag.name)

      get wiki_pages_path, params: { search: { tag: { is_deprecated: false }}}, as: :json
      assert_response :success
      assert_equal([wiki_page.id], response.parsed_body.pluck("id"))

      get wiki_pages_path, params: { search: { tag: false }}, as: :json
      assert_response 422
      assert_equal("tag must be a hash", response.parsed_body["message"])
    end

    should "remove nested `search` params that only contain blank values from the URL" do
      get tags_path(search: { name: "touhou", wiki_page: { title: "" }}), as: :json

      assert_redirected_to tags_path(search: { name: "touhou" })
    end

    should "keep the API key and other params when removing blank `search` params from the URL" do
      api_key = create(:api_key)
      tag = create(:tag, name: "aaa")
      create(:tag, name: "bbb")

      get tags_path(format: :json, search: { name: "aaa", category: "" }, only: "id", login: api_key.user.name, api_key: api_key.key)
      assert_response :redirect
      follow_redirect!
      assert_response :success
      assert_equal([{ "id" => tag.id }], response.parsed_body)
      assert_equal(2, api_key.reload.uses)
    end

    should "allow API requests from other sites" do
      get tags_path, as: :json

      assert_response :success
      assert_equal("*", response.headers["Access-Control-Allow-Origin"])
    end

    should "ignore invalid `search` params" do
      get tags_path(search: "foo"), as: :json
      assert_response :success

      get tags_path("search[]": "foo"), as: :json
      assert_response :success
    end

    should "support the only parameter" do
      create(:post)
      get posts_path(only: "id,rating,score"), as: :json

      assert_response :success
      assert_equal(%w[id rating score].sort, response.parsed_body.first.keys.sort)
    end

    should "return the correct root element name for empty xml responses" do
      get tags_path, as: :xml

      assert_response :success
      assert_equal("tags", response.parsed_body.root.name)
      assert_equal(0, response.parsed_body.root.children.size)
    end

    should "return the same attributes in the XML API as in the JSON API" do
      user = create(:user)
      note = as(user) { create(:note) }
      wiki_page = as(user) { create(:wiki_page) }

      get post_path(note.post, format: :json)
      json = response.parsed_body
      get post_path(note.post, format: :xml)
      assert_equal(json.keys.sort, response.parsed_body.root.element_children.map { it.name.underscore }.sort)
      assert_equal(json["id"].to_s, response.parsed_body.at_xpath("post/id").text)

      get notes_path(format: :json)
      json = response.parsed_body.sole
      get notes_path(format: :xml)
      assert_equal(json.keys.sort, response.parsed_body.xpath("notes/note").sole.element_children.map { it.name.underscore }.sort)
      assert_equal(note.id.to_s, response.parsed_body.at_xpath("notes/note/id").text)

      get wiki_page_path(wiki_page, format: :json)
      json = response.parsed_body
      get wiki_page_path(wiki_page, format: :xml)
      assert_equal(json.keys.sort, response.parsed_body.root.element_children.map { it.name.underscore }.sort)
      assert_equal(wiki_page.id.to_s, response.parsed_body.at_xpath("wiki-page/id").text)
    end

    context "for the only= param" do
      setup do
        @post = create(:post)
      end

      should "support simple fields" do
        get posts_path(only: "id,md5,rating,score", limit: 1), as: :json

        assert_response :success
        assert_equal(%w[id md5 rating score].sort, response.parsed_body.sole.keys.sort)
      end

      should "ignore nil nested includes" do
        @post = create(:post, parent: nil)

        get posts_path(only: "id,parent[id]", limit: 1), as: :json

        assert_response :success
        assert_equal(["id"], response.parsed_body.sole.keys)
      end

      should "support nested includes that are only nil for some of the records" do
        approver = create(:approver)
        create(:post, parent: @post, approver: nil)
        create(:post, parent: @post, approver: approver)

        get post_path(@post, only: "id,children[approver[id]]"), as: :json

        assert_response :success
        assert_equal([{ "id" => approver.id }], response.parsed_body["children"].pluck("approver").compact)
      end

      should "support API attributes" do
        get posts_path(only: "id,file_url", limit: 1), as: :json

        assert_response :success
        assert_equal(%w[id file_url].sort, response.parsed_body.first.keys.sort)
      end

      should "ignore unknown fields" do
        get posts_path(only: "id,bogus", limit: 1), as: :json

        assert_response :success
        assert_equal(%w[id], response.parsed_body.sole.keys)
      end

      should "support blank field lists" do
        get posts_path(only: "", limit: 1), as: :json

        assert_response :success
        assert_equal([], response.parsed_body.sole.keys)
      end

      should "return an error for field lists that are too long" do
        get posts_path(only: "id," * 500, limit: 1), as: :json

        assert_response 422
        assert_equal("ParameterBuilder::Error", response.parsed_body["error"])
      end

      should "return a param length error for field lists that are too long using a POST request with _method=GET" do
        post posts_path(format: :json), params: { _method: "GET", limit: 1, only: "id," * ParameterBuilder::MAX_LENGTH }, as: :url_encoded

        assert_response 422
        assert_equal("ParameterBuilder::Error", response.parsed_body["error"])
      end

      should "return an error for field lists that are nested too deeply" do
        get posts_path(only: "id,#{"parent[" * 9}id#{"]" * 9}", limit: 1), as: :json

        assert_response 422
        assert_equal("ParameterBuilder::Error", response.parsed_body["error"])
      end

      should "return an error response for unbalanced opening brackets" do
        get posts_path(only: "id,comments[body", limit: 1), as: :json

        assert_response 422
        assert_equal("ParameterBuilder::Error", response.parsed_body["error"])
      end

      should "return an error response for unbalanced closing brackets" do
        get posts_path(only: "id,comments[body]]", limit: 1), as: :json

        assert_response 422
        assert_equal("ParameterBuilder::Error", response.parsed_body["error"])
      end

      should "return an error when including too many records" do
        create_list(:comment, 3, post: @post)

        stub_const(ParameterBuilder, :MAX_INCLUDED_RECORDS, 3) do
          get posts_path(tags: "id:#{@post.id}", only: "id,comments[creator]", limit: 1), as: :json
        end

        assert_response 422
        assert_equal("ParameterBuilder::Error", response.parsed_body["error"])
      end

      should "allow including records up to the limit" do
        create_list(:comment, 3, post: @post)

        stub_const(ParameterBuilder, :MAX_INCLUDED_RECORDS, 3) do
          get posts_path(tags: "id:#{@post.id}", only: "id,comments", limit: 1), as: :json
        end

        assert_response :success
        assert_equal(3, response.parsed_body.sole["comments"].size)
      end

      should "support POST requests overridden to GET" do
        post posts_path(format: :json), params: { _method: "GET", limit: 1, only: "id,rating,score" }, as: :url_encoded

        assert_response :success
        assert_equal(%w[id rating score].sort, response.parsed_body.sole.keys.sort)
      end

      should "support nested fields" do
        create(:comment, post: @post)

        get posts_path(only: "id,rating,comments[body,creator[name]],notes", limit: 1), as: :json

        assert_response :success
        assert_equal(%w[id rating comments notes].sort, response.parsed_body.sole.keys.sort)

        comments = response.parsed_body.sole["comments"]
        assert_equal(%w[body creator].sort, comments.sole.keys.sort)
        assert_equal(%w[name].sort, comments.sole["creator"].keys)
      end

      should "overwrite duplicate nested includes" do
        create_list(:comment, 2, post: @post)

        get posts_path(only: "id,comments[body,creator[name]],comments[creator[id]]", limit: 1), as: :json

        assert_response :success
        comments = response.parsed_body.sole["comments"]
        assert_equal(2, comments.size)
        assert_equal(%w[creator].sort, comments.first.keys.sort)
        assert_equal(%w[id].sort, comments.first["creator"].keys.sort)
      end

      should "avoid recursive has_many expansion for nested children includes" do
        parent = create(:post)
        child = create(:post, parent: parent)
        create(:post, parent: child)

        get posts_path(tags: "id:#{parent.id}", only: "id,children[id,children[id,children[id]]]", limit: 1), as: :json
        assert_response :success

        post = response.parsed_body.sole
        assert_equal(parent.id, post["id"])
        assert_equal(%w[children id], post.keys.sort)
        assert_equal(["id"], post["children"].first.keys)
      end

      should "work for nested includes of empty has_many associations" do
        post = create(:post)

        get posts_path(tags: "id:#{post.id}", only: "id,parent[id],children[id]", limit: 1), as: :json
        assert_response :success
        assert_equal({ "id" => post.id, "children" => [] }, response.parsed_body.sole)
      end

      should "not include associations whose foreign key is hidden" do
        create(:comment, post: @post, is_deleted: true)
        create(:post_disapproval, post: create(:pending_post))

        get comments_path(group_by: :comment, only: "id,creator[name],updater"), as: :json
        assert_response :success
        assert_equal(%w[id], response.parsed_body.sole.keys)

        get_auth post_disapprovals_path(only: "id,user[name],post[id]"), create(:user), as: :json
        assert_response :success
        assert_equal(%w[id post], response.parsed_body.sole.keys.sort)
      end

      should "not include hidden methods when only some nested records hide them" do
        visible_child = create(:post, parent: @post)
        banned_child = create(:post, parent: @post, is_banned: true)

        get post_path(@post, only: "children[id,file_url]"), as: :json
        assert_response :success

        children = response.parsed_body["children"].index_by { it["id"] }
        assert_equal(%w[file_url id], children[visible_child.id].keys.sort)
        assert_equal(%w[id], children[banned_child.id].keys)
      end

      should "not include hidden associations when only some nested records hide them" do
        create(:comment, post: @post, is_deleted: false)
        create(:comment, post: @post, is_deleted: true)

        get posts_path(only: "id,comments[is_deleted,creator[name]]", limit: 1), as: :json
        assert_response :success

        comments = response.parsed_body.sole["comments"].index_by { it["is_deleted"] }
        assert_equal(%w[creator is_deleted], comments[false].keys.sort)
        assert_equal(%w[is_deleted], comments[true].keys)
      end
    end
  end

  # @rbs fields: Hash[String, [String, String]] -- A hash of field names to [content type, value] pairs.
  # @rbs return: String -- A multipart/form-data body with the boundary "xyz".
  def multipart_body(fields)
    parts = fields.map do |name, (content_type, value)|
      "--xyz\r\nContent-Disposition: form-data; name=\"#{name}\"\r\nContent-Type: #{content_type}\r\n\r\n".b + value.b + "\r\n".b
    end

    parts.join.b + "--xyz--\r\n".b
  end
end
