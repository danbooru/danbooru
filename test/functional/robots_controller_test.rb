require "test_helper"

class RobotsControllerTest < ActionDispatch::IntegrationTest
  context "index action" do
    should "allow posts but not searches that are slow or useless with web crawlers enabled" do
      Danbooru.config.stubs(:allow_web_crawlers?).returns(true)
      get robots_path(format: :text)

      assert_response :success
      assert_match(%r{^Allow: /posts$}, response.body)
      assert_match(%r{^Disallow: /posts\?\*tags=source:\*$}, response.body)
      assert_match(%r{^Disallow: /post_versions$}, response.body)
    end

    should "block the new wiki page form, but not wiki pages with names that start with new" do
      Danbooru.config.stubs(:allow_web_crawlers?).returns(true)
      get robots_path(format: :text)

      assert_response :success
      assert_match(%r{^Allow: /wiki_pages}, response.body)
      assert_match(%r{^Disallow: /wiki_pages/new\$$}, response.body)
      assert_no_match(%r{^Disallow: /wiki_pages/new$}, response.body)
    end

    should "disallow everything and not list any sitemaps with web crawlers disabled" do
      Danbooru.config.stubs(:allow_web_crawlers?).returns(false)
      create(:user)
      get robots_path(format: :text)

      assert_response :success
      assert_match(%r{^Disallow: /$}, response.body)
      assert_no_match(/^Allow:/, response.body)
      assert_no_match(/^Sitemap:/, response.body)
    end

    should "only list the sitemaps of pages that exist" do
      Danbooru.config.stubs(:allow_web_crawlers?).returns(true)
      user = create(:user)
      create(:artist, is_deleted: true)
      as(user) { create(:wiki_page, is_deleted: true) }
      get robots_path(format: :text)

      assert_response :success
      assert_equal([sitemap_url(format: :xml, sitemap: "users")], response.body.scan(/^Sitemap: (.*)$/).flatten)
    end

    should "list the sitemaps of every kind of page" do
      Danbooru.config.stubs(:allow_web_crawlers?).returns(true)
      user = create(:user)
      as(user) do
        create(:artist)
        create(:forum_topic, creator: user)
        create(:pool)
        create(:post)
        create(:wiki_page)
      end
      get robots_path(format: :text)

      assert_response :success
      assert_equal(
        %w[artists forum_topics pools posts tags users wiki_pages].map { |name| sitemap_url(format: :xml, sitemap: name) },
        response.body.scan(/^Sitemap: (.*)$/).flatten,
      )
    end

    should "not delete stale beta feature cookies, because the response is publicly cached" do
      cookies[:beta_feature_removed_feature] = "true"
      get robots_path(format: :text)

      assert_response :success
      assert_equal(true, response.cache_control[:public])
      assert_no_match(/beta_feature/, response.headers["Set-Cookie"].to_s)
    end
  end
end
