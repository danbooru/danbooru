require "test_helper"

class AutocompleteControllerTest < ActionDispatch::IntegrationTest
  def autocomplete(query, type = "tag_query")
    get autocomplete_index_path(search: { query: query, type: type })
    assert_response :success

    response.parsed_body.css("li").pluck("data-autocomplete-value")
  end

  def assert_autocomplete_equals(expected_value, query, type = "tag_query")
    assert_equal(expected_value, autocomplete(query, type))
  end

  def assert_autocomplete_highlights(expected_results, query, type = "tag_query")
    get autocomplete_index_path(search: { query: query, type: type })
    assert_response :success

    results = response.parsed_body.css("li a").map do |html|
      html.inner_html.strip.remove(%r{</?span>}).gsub(%r{<b>(.*?)</b>}) { $1.upcase }
    end

    assert_equal(results, expected_results)
  end

  context "Autocomplete controller" do
    context "index action" do
      should "be rate limited" do
        user = create(:user)
        Danbooru.config.stubs(:rate_limits_enabled?).returns(true)
        create(:rate_limit, action: "autocomplete:index", key: user.cache_key, limited: true)

        get_auth autocomplete_index_path(search: { query: "azur", type: "tag_query" }), user

        assert_response 429
      end

      should "not include the rate limit in publicly cached responses" do
        Danbooru.config.stubs(:rate_limits_enabled?).returns(true)

        get autocomplete_index_path(format: :json, search: { query: "azur", type: "tag_query" })
        assert_equal(true, response.cache_control[:public])
        assert_nil(response.headers["X-Rate-Limit"])

        get autocomplete_index_path(search: { query: "azur", type: "tag_query" })
        assert_nil(response.cache_control[:public])
        assert_not_nil(response.headers["X-Rate-Limit"])
      end

      should "return an error for search params that aren't strings" do
        get autocomplete_index_path(format: :json, search: { query: ["hair"], type: "tag" })
        assert_response 400

        get autocomplete_index_path(format: :json, search: { query: { x: "hair" }, type: "tag" })
        assert_response 400

        get autocomplete_index_path(format: :json, search: { query: "hair", type: ["tag"] })
        assert_response 400

        get autocomplete_index_path(format: :json, search: { query: "hair", type: { x: "tag" }})
        assert_response 400
      end

      should "work for XHR requests" do
        create(:tag, name: "azur_lane")

        get autocomplete_index_path(format: :html, search: { query: "azur", type: "tag_query" }), headers: { "Accept" => "*/*" }, xhr: true

        assert_response :success
        assert_equal("text/html", response.media_type)
        assert_equal(true, response.cache_control[:public])
        assert_equal(["azur_lane"], response.parsed_body.css("li").map { |html| html["data-autocomplete-value"] })
      end

      should "include whether each tag is deprecated" do
        create(:tag, name: "azur_lane", post_count: 2)
        create(:tag, name: "azur_lane_(old)", post_count: 1, is_deprecated: true)

        get autocomplete_index_path(search: { query: "azur", type: "tag_query" })

        assert_response :success
        assert_select "li[data-autocomplete-value='azur_lane'][data-autocomplete-is-deprecated='false']"
        assert_select "li[data-autocomplete-value='azur_lane_(old)'][data-autocomplete-is-deprecated='true']"
      end

      should "privately cache OpenSearch suggestions when the URL has no format extension" do
        create(:tag, name: "azur_lane")
        path = autocomplete_index_path(search: { query: "azur", type: "opensearch" })

        get path, as: :json

        assert_response :success
        assert_equal("application/json", response.media_type)
        assert_equal(["azur", ["azur_lane"]], response.parsed_body)
        assert_match(/\bprivate\b/, response.headers["Cache-Control"])
        assert_includes(response.headers["Vary"].to_s.split(/,\s*/), "Accept")

        get path, headers: { "Accept" => "application/xml" }

        assert_response :success
        assert_equal("application/xml", response.media_type)
        assert_match(/\bprivate\b/, response.headers["Cache-Control"])
        assert_includes(response.headers["Vary"].to_s.split(/,\s*/), "Accept")
      end

      should "publicly cache OpenSearch suggestions with a JSON extension" do
        create(:tag, name: "azur_lane")

        get autocomplete_index_path(format: :json, search: { query: "azur", type: "opensearch" })

        assert_response :success
        assert_equal(["azur", ["azur_lane"]], response.parsed_body)
        assert_equal(true, response.cache_control[:public])
      end

      should "work for simple tag queries" do
        create(:tag, name: "azur_lane")

        assert_autocomplete_equals(["azur_lane"], "azur")
        assert_autocomplete_equals(["azur_lane"], "AZUR")

        assert_autocomplete_equals(["rating:sensitive"], "rating:s")
        assert_autocomplete_equals(["rating:sensitive"], "-rating:s")
      end

      should "match tags containing the given words" do
        create(:user, name: "foobar")
        as(create(:user)) { create(:pool, name: "foobar") }
        create(:tag, name: "short_hair", post_count: 15_000)
        create(:tag, name: "long_hair", post_count: 10_000)
        create(:tag, name: "very_long_hair", post_count: 5_000)
        create(:tag, name: "absurdly_long_hair", post_count: 1_000)
        create(:tag, name: "souryuu_asuka_langley")
        create(:tag, name: "crying_with_eyes_open")
        create(:tag, name: "open_mouth")
        create(:tag, name: "black_hair")
        create(:tag, name: "original")
        create(:tag_alias, antecedent_name: "dark_hair", consequent_name: "black_hair")
        create(:tag_alias, antecedent_name: "oc", consequent_name: "original")

        assert_autocomplete_equals(%w[long_hair very_long_hair absurdly_long_hair], "long_hair")
        assert_autocomplete_equals(%w[souryuu_asuka_langley], "asuka")
        assert_autocomplete_equals(%w[crying_with_eyes_open], "open_eyes")
        assert_autocomplete_equals(%w[open_mouth], "mouth_open")
        assert_autocomplete_equals(%w[black_hair], "dark")
        assert_autocomplete_equals(%w[original], "oc")

        assert_autocomplete_equals(["user:foobar"], "user:foo")
        assert_autocomplete_equals(["pool:foobar"], "pool:foo")
      end

      should "work for a tag containing two backslashes in a row" do
        create(:tag, name: 'foo\\\\bar_baz', post_count: 1)

        get autocomplete_index_path(search: { query: 'foo\\\\bar_b', type: "tag_query" })
        assert_response :success
        assert_equal(['foo\\\\bar_baz'], response.parsed_body.css("li").pluck("data-autocomplete-value"))
      end

      should "highlight matches correctly" do
        create(:tag, name: "short_hair")
        create(:tag, name: "very_long_hair")
        create(:tag, name: "short_shorts")
        create(:tag, name: "sleeves_rolled_up")
        create(:tag, name: "jack-o'-lantern")
        create(:tag, name: %q{don't_say_"lazy"})

        assert_autocomplete_highlights([%q{don't say "LAZY"}], "lazy")

        assert_autocomplete_highlights(["VERY long hair"], "very")
        assert_autocomplete_highlights(["very LONG hair"], "long")
        assert_autocomplete_highlights(["short HAIR", "very long HAIR"], "hair")

        assert_autocomplete_highlights(["SLEEVES ROLLED UP"], "sleeves_rolled_up")
        assert_autocomplete_highlights(["SLEEVES ROLLED UP"], "rolled-up_sleeves")

        assert_autocomplete_highlights(["JACK-O'-LANTERN"], "jack-o'-lantern")
        assert_autocomplete_highlights(["JACK-O'-LANTERN"], "jack_o'_lantern")
        assert_autocomplete_highlights(["JACK-O'-LANTERN"], "jack_o_lantern")

        assert_autocomplete_highlights(["SHORT hair", "SHORT SHORTs"], "short")
        assert_autocomplete_highlights(["SHORT SHOrts", "SHORT hair"], "short_sho")

        assert_autocomplete_highlights(["VERY long hair"], "very*")
        assert_autocomplete_highlights(["very LONG hair"], "*long*")
        assert_autocomplete_highlights(["short HAIR", "very long HAIR"], "*hair")
        assert_autocomplete_highlights(["VEry LOng HAir"], "*ve*lo*ha*")
        assert_autocomplete_highlights(["vERy lONg hAIr"], "*er*on*ai*")
        assert_autocomplete_highlights(["veRY loNG haIR"], "*ry*ng*ir*")
      end

      should "highlight saved search labels containing an escaped wildcard" do
        user = create(:user)
        create(:saved_search, query: "bkub", labels: ["a*b"], user: user)

        get_auth autocomplete_index_path(search: { query: 'search:a\*b', type: "tag_query" }), user

        assert_response :success
        assert_equal("<b>a*b</b>", response.parsed_body.at_css("li a").inner_html.strip)
      end

      should "highlight saved search labels matched by a long run of wildcards" do
        user = create(:user)
        create(:saved_search, query: "bkub", labels: ["a*b"], user: user)

        get_auth autocomplete_index_path(search: { query: "search:#{"*" * 5000}a\\*b", type: "tag_query" }), user

        assert_response :success
        assert_equal("<b>a*b</b>", response.parsed_body.at_css("li a").inner_html.strip)
      end

      should "only highlight the text before the wildcard when it follows an escaped asterisk" do
        user = create(:user)
        create(:saved_search, query: "bkub", labels: ["a*bc"], user: user)

        get_auth autocomplete_index_path(search: { query: 'search:a\**', type: "tag_query" }), user
        assert_equal("<b>a*</b><span>bc</span>", response.parsed_body.at_css("li a").inner_html.strip)
      end

      should "work for a missing type" do
        create(:tag, name: "azur_lane")

        get autocomplete_index_path(search: { query: "azur" }), as: :json

        assert_response :success
        assert_equal([], response.parsed_body)
      end

      should "work for the AND and OR keywords" do
        create(:tag, name: "android")
        create(:tag, name: "original")

        assert_autocomplete_equals(["android"], "and")
        assert_autocomplete_equals(["original"], "or")
      end

      should "clamp oversized limit values" do
        101.times { |i| create(:tag, name: "tag_#{i}") }

        get autocomplete_index_path(search: { query: "tag_", type: "tag_query" }, limit: 1_000_000)

        assert_response :success
        assert_equal(100, response.parsed_body.css("li").count)
      end

      should "not set session cookies when the response is publicly cached" do
        create(:tag, name: "azur_lane")

        get autocomplete_index_path(format: :html, search: { query: "azur", type: "tag_query" })

        assert_response :success
        assert_equal(true, response.cache_control[:public])
        assert_equal({}, response.cookies)
      end

      should "not publicly cache user-dependent metatag completions in a query with one tag" do
        @user = create(:gold_user)
        create(:favorite_group, creator: @user, name: "private_group", is_public: false)

        get_auth autocomplete_index_path(format: :html, search: { query: "touhou favgroup:priv", type: "tag_query" }), @user

        assert_response :success
        assert_equal(["favgroup:private_group"], response.parsed_body.css("li").pluck("data-autocomplete-value"))
        assert_not_equal(true, response.cache_control[:public])
      end

      should "not publicly cache user completions in a query with one tag" do
        create(:user, name: "albert", post_upload_count: 100)
        @user = create(:user, name: "alfred", post_upload_count: 1)

        get_auth autocomplete_index_path(format: :html, search: { query: "touhou user:al", type: "tag_query" }), @user

        assert_response :success
        assert_equal(["user:alfred", "user:albert"], response.parsed_body.css("li").pluck("data-autocomplete-value"))
        assert_not_equal(true, response.cache_control[:public])
      end

      should "publicly cache metatag completions that don't depend on the user in a query with one tag" do
        get autocomplete_index_path(format: :html, search: { query: "touhou rating:g", type: "tag_query" })

        assert_response :success
        assert_equal(["rating:general"], response.parsed_body.css("li").pluck("data-autocomplete-value"))
        assert_equal(true, response.cache_control[:public])
      end

      should "publicly cache metatag completions that don't depend on the user in a query without any tags" do
        get autocomplete_index_path(format: :html, search: { query: "rating:g", type: "tag_query" })

        assert_response :success
        assert_equal(["rating:general"], response.parsed_body.css("li").pluck("data-autocomplete-value"))
        assert_equal(true, response.cache_control[:public])
        assert_equal({}, response.cookies)
      end

      should "not use the current user's time zone in publicly cached API results" do
        @user = create(:user, time_zone: "Asia/Tokyo")
        create(:tag, name: "long_hair", post_count: 10)

        get autocomplete_index_path(format: :json, search: { query: "long", type: "tag_query" })
        anonymous_results = response.parsed_body

        get_auth autocomplete_index_path(format: :json, search: { query: "long", type: "tag_query" }), @user

        assert_response :success
        assert_equal(true, response.cache_control[:public])
        assert_equal(["long_hair"], response.parsed_body.pluck("value"))
        assert_equal(anonymous_results, response.parsed_body)
      end

      should "not publicly cache user completions in a query without any tags" do
        @user = create(:user, name: "alfred")

        get_auth autocomplete_index_path(format: :html, search: { query: "user:al", type: "tag_query" }), @user

        assert_response :success
        assert_equal(["user:alfred"], response.parsed_body.css("li").pluck("data-autocomplete-value"))
        assert_not_equal(true, response.cache_control[:public])
      end

      should "list an exact match first under its own name when one of its aliases matches too" do
        create(:tag, name: "blue_eyes", post_count: 500)
        create(:tag, name: "blue_eyes_white_dragon", post_count: 5000)
        create(:tag_alias, antecedent_name: "blue_eyes_(color)", consequent_name: "blue_eyes")

        assert_equal(["blue_eyes", "blue_eyes_white_dragon"], autocomplete("blue_eyes"))
        assert_select "li[data-autocomplete-value='blue_eyes'] .autocomplete-antecedent", count: 0
      end

      should "return nothing for saved searches when logged out" do
        create(:saved_search, query: "bkub", labels: ["artists"], user: create(:user))

        assert_equal([], autocomplete("search:a"))
      end
    end
  end
end
