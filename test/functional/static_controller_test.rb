require "test_helper"

class StaticControllerTest < ActionDispatch::IntegrationTest
  context "site_map action" do
    should "not link to moderator pages for anonymous users" do
      get site_map_path

      assert_response :success
      assert_select "#c-static a[href='#{posts_path}']"
      assert_select "#c-static a[href='#{user_actions_path}']", count: 0
      assert_select "#c-static a[href='#{ip_bans_path}']", count: 0
    end

    should "link to moderator pages for admins" do
      get_auth site_map_path, create(:admin_user)

      assert_response :success
      assert_select "#c-static a[href='#{user_actions_path}']"
      assert_select "#c-static a[href='#{ip_bans_path}']"
    end

    should "only link to pages that members can view" do
      user = create(:user)
      get_auth site_map_path, user
      assert_response :success

      links = css_select("#c-static a[href^='/']").pluck("href").grep_v(%r{\A/wiki_pages/help:}).uniq
      assert_includes(links, posts_path)

      failed = links.reject do |link|
        get_auth link, user
        response.successful?
      end

      assert_equal([], failed)
    end

    should "only link to pages that moderators can view" do
      user = create(:moderator_user)
      get_auth site_map_path, user, reauthenticate: true
      assert_response :success

      links = css_select("#c-static a[href^='/']").pluck("href").grep_v(%r{\A/wiki_pages/help:}).uniq
      assert_includes(links, ip_bans_path)

      failed = links.reject do |link|
        get_auth link, user
        response.successful?
      end

      assert_equal([], failed)
    end
  end

  context "sitemap action" do
    [Artist, ForumTopic, Pool, Post, User, WikiPage].each do |klass|
      should "link to a sitemap of the #{klass.model_name.plural}" do
        record = as(create(:user)) { create(klass.model_name.singular.to_sym) }
        get sitemap_path(sitemap: klass.model_name.plural), as: :xml

        assert_response :success

        get response.parsed_body.css("sitemap loc").last.text

        assert_response :success
        assert_includes(response.parsed_body.css("url > loc").map(&:text), polymorphic_url(record))
      end
    end

    should "link to a sitemap of the tags" do
      create(:tag, name: "touhou", post_count: 1)
      get sitemap_path(sitemap: "tags"), as: :xml

      assert_response :success

      get response.parsed_body.css("sitemap loc").last.text

      assert_response :success
      assert_equal([posts_url(tags: "touhou")], response.parsed_body.css("url > loc").map(&:text))
    end

    should "not include deleted pools" do
      pool = as(create(:user)) { create(:pool) }
      as(create(:user)) { create(:pool, is_deleted: true) }
      get sitemap_path(sitemap: "pools"), as: :xml
      get response.parsed_body.css("sitemap loc").last.text

      assert_equal([pool_url(pool)], response.parsed_body.css("url > loc").map(&:text))
    end

    should "work when the sitemap is empty" do
      get sitemap_path(sitemap: "pools"), as: :xml

      assert_response :success
    end

    should "return 404 for an unknown sitemap" do
      get sitemap_path(sitemap: "comments"), as: :xml
      assert_response 404

      get sitemap_path, as: :xml
      assert_response 404

      get sitemap_path(sitemap: ["posts"]), as: :xml
      assert_response 404
    end
  end

  context "dtext_help action" do
    should "open the DText help in a dialog" do
      get dtext_help_path(format: :js), xhr: true

      assert_response :success
      assert_includes(response.body, "Danbooru.Dialog.open(")
    end
  end

  context "terms_of_service action" do
    should "render" do
      get terms_of_service_path

      assert_response :success
      assert_select "h1", text: "Terms of Service"
    end
  end

  context "privacy_policy action" do
    should "render" do
      get privacy_policy_path

      assert_response :success
      assert_select "h1", text: "Privacy Policy"
    end
  end

  context "2257 action" do
    should "render" do
      get usc_2257_path

      assert_response :success
      assert_select "h1", text: "18 U.S.C. §2257 Compliance Statement"
    end
  end

  context "not_found action" do
    should "return the 404 page for GET requests" do
      get "/qwoiqogieqg"
      assert_response 404
    end

    should "return the 404 page for POST requests" do
      post "/qwoiqogieqg"
      assert_response 404
    end

    should "return a 404 for HEAD requests" do
      head "/qwoiqogieqg"

      assert_response 404
    end

    should "return a JSON response for a 404'd JSON request" do
      get "/qwoiqogieqg", as: :json

      assert_response 404
      assert_equal("Page not found", response.parsed_body["message"])
    end

    should "return an XML response for a 404'd XML request" do
      get "/qwoiqogieqg", as: :xml

      assert_response 404
      assert_equal("Page not found", response.parsed_body.xpath("result/message").text)
    end

    should "return a JS response for a 404'd .js request" do
      get "/qwoiqogieqg.js"

      assert_response 404
      assert_equal("", response.body)
    end

    should "return the 404 page for a request with an unknown or image file extension" do
      get "/qwoiqogieqg.abc"
      assert_response 404
      assert_equal("text/html", response.media_type)
      assert_select "#a-not-found h1", text: "Page not found"

      get "/qwoiqogieqg.png"
      assert_response 404
      assert_equal("text/html", response.media_type)
      assert_select "#a-not-found h1", text: "Page not found"
    end

    should "return an XML response for a 404'd Atom request" do
      get "/qwoiqogieqg.atom"

      assert_response 404
      assert_equal("application/atom+xml", response.media_type)
      assert_equal("Page not found", Nokogiri::XML(response.body, &:strict).xpath("/result/message").text)
    end

    should "link to the previous page when there is a referrer" do
      get "/qwoiqogieqg", headers: { Referer: tags_url }

      assert_response 404
      assert_select "#a-not-found a[href='#{tags_url}']", text: "Return to previous page"
    end

    should "not link to the previous page when there is no referrer" do
      get "/qwoiqogieqg"

      assert_response 404
      assert_select "#a-not-found a", text: "Return to previous page", count: 0
    end

    should "not link to the previous page when the referrer can't be parsed" do
      get "/qwoiqogieqg", headers: { Referer: "#{root_url}wiki_pages/a|b" }

      assert_response 404
      assert_select "#a-not-found a", text: "Return to previous page", count: 0
    end

    should "render the 404 page when page_not_found_pool_id is configured" do
      as(create(:user)) do
        @post = create(:post, tag_string: "artist:bkub")
        @pool = create(:pool, post_ids: [@post.id])
        Danbooru.config.stubs(:page_not_found_pool_id).returns(@pool.id)
      end

      get "/qwoiqogieqg"

      assert_response 404
      assert_select "#c-static #a-not-found img", count: 1
    end
  end

  context "bookmarklet action" do
    should "link to the upload page on this site" do
      get bookmarklet_path

      assert_response :success
      assert_select "a[href^='javascript:']", text: "Post to #{Danbooru.config.app_name}" do |links|
        assert_includes(links.sole["href"], "http://www.example.com/uploads/new?url=")
      end
    end
  end

  context "contact action" do
    should "show the contact info from the config" do
      Danbooru.config.stubs(:contact_page_html).returns("<p class='contact-info'>Email us</p>")
      get contact_path

      assert_response :success
      assert_select "#a-contact p.contact-info", text: "Email us"
    end
  end

  context "keyboard_shortcuts action" do
    should "render" do
      get keyboard_shortcuts_path

      assert_response :success
      assert_select "#a-keyboard-shortcuts"
    end

    should "return a dialog for a .js request" do
      get keyboard_shortcuts_path, xhr: true, as: :js

      assert_response :success
      assert_includes response.body, "Danbooru.Dialog.open("
    end
  end

  context "opensearch action" do
    should "return the URLs for searching and autocompleting tags" do
      get opensearch_path, as: :xml

      assert_response :success
      assert_equal(
        ["http://www.example.com/posts?tags={searchTerms}&utm_source=opensearch", "http://www.example.com/autocomplete.json?search[query]={searchTerms}&type=tags&search[type]=opensearch"],
        response.parsed_body.remove_namespaces!.xpath("//Url/@template").map(&:value),
      )
    end

    should "be publicly cached without setting the session cookie" do
      get login_path
      assert_not_nil(cookies[Danbooru.config.session_cookie_name])

      get opensearch_path(format: :xml)

      assert_response :success
      assert_match(/public/, response.headers["Cache-Control"])
      assert_match(/max-age=86400/, response.headers["Cache-Control"])
      assert_nil(response.headers["Set-Cookie"].to_s[/#{Danbooru.config.session_cookie_name}=/])
    end
  end

  context "colors action" do
    should "render" do
      get colors_path

      assert_response :success
      assert_select "h1", text: "Colors"
    end
  end

  context "components action" do
    should "render" do
      get components_path

      assert_response :success
      assert_select "h1", text: "Components"
    end

    should "only use SVG icons that exist in the sprite sheet" do
      get components_path

      symbols = Nokogiri::XML(Rails.public_path.join("images/icons.svg").read).css("symbol").pluck("id")
      icons = css_select("svg.svg-icon use").map { |use| use["href"].split("#").last }
      assert_not_empty(icons)
      assert_equal([], icons - symbols)
    end

    should "show the logo of each site" do
      get components_path

      assert_response :success
      assert_select "img[src*='pixiv-logo']"
      assert_select "img[src*='-logo']", minimum: IconHelper::SITE_ICONS.size
    end
  end
end
