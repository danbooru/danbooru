require "test_helper"

class DtextLinksControllerTest < ActionDispatch::IntegrationTest
  setup do
    @user = create(:user)
    @mod = create(:mod_user)
    @secret_forum = create(:forum_post, topic: build(:forum_topic, title: "mod thread", min_level: 40), body: "[[hidden link]]")
    as(@user) do
      @wiki = create(:wiki_page, title: "case", body: "[[test]]")
      @forum = create(:forum_post, topic: build(:forum_topic, title: "blah"), body: "[[case]]")
      @forum_with_post_link = create(:forum_post, topic: @forum.topic, body: "See forum ##{@forum.id} and topic ##{@forum.topic_id}")
      @pool = create(:pool, description: "[[case]]")
      create(:tag, name: "test")
    end
  end

  context "index action" do
    should "render" do
      get dtext_links_path
      assert_response :success
      assert_select "a[href=?]", forum_post_path(@forum), text: "forum ##{@forum.id}"
      assert_select "a[href=?]", forum_topic_path(@forum.topic), text: "topic ##{@forum.topic_id}"
    end

    should "render when a wiki page links to a blank title" do
      as(@user) { create(:wiki_page, title: "blank_links", body: "[[~~]] [[_]] [[touhou]]") }
      get dtext_links_path(search: { WikiPage: { title: "blank_links" }})

      assert_response :success
      assert_select "td.link-column a", text: "touhou"
    end

    should "link to external sites, posts, and media assets" do
      post = create(:post)
      as(@user) { create(:wiki_page, body: "https://www.example.com/test\n\n* !post ##{post.id}\n* !asset ##{post.media_asset.id}") }
      get dtext_links_path(search: { model_type: "WikiPage" })

      assert_response :success
      assert_select "td.link-column a[href='https://www.example.com/test']"
      assert_select "td.link-column a[href='#{post_path(post)}']", text: "post ##{post.id}"
      assert_select "td.link-column a[href='#{media_asset_path(post.media_asset)}']", text: "asset ##{post.media_asset.id}"
    end

    should "show mailto: links" do
      as(@user) { create(:wiki_page, title: "contact", body: "mailto:foo@example.com") }
      get dtext_links_path(search: { WikiPage: { title: "contact" }})

      assert_response :success
      assert_select "td.link-column", text: /mailto:foo@example.com/
    end

    should "include the embedded post and the linked wiki and tag in the API" do
      post = create(:post)
      create(:tag, name: "touhou")
      as(@user) do
        create(:wiki_page, title: "touhou", body: "series")
        create(:wiki_page, title: "embeds", body: "[[touhou]]\n\n* !post ##{post.id}")
      end

      get dtext_links_path(format: :json, search: { WikiPage: { title: "embeds" }}, only: "link_type,embedded_post[id],linked_wiki[title],linked_tag[name]")

      assert_response :success
      links = response.parsed_body.index_by { |link| link["link_type"] }
      assert_equal(post.id, links["embedded_post"]["embedded_post"]["id"])
      assert_equal("touhou", links["wiki_link"]["linked_wiki"]["title"])
      assert_equal("touhou", links["wiki_link"]["linked_tag"]["name"])
    end

    should "show the links of a pool with the same ID as a forum post the user can't see" do
      id = @pool.id + @forum_with_post_link.id
      create(:forum_post, id: id, topic: @secret_forum.topic, body: "[[vocaloid]]")
      pool = as(@user) { create(:pool, id: id, description: "[[vocaloid]]") }

      get dtext_links_path(search: { link_target: "vocaloid" }), as: :json
      assert_response :success
      assert_equal([["Pool", pool.id]], response.parsed_body.map { |link| link.values_at("model_type", "model_id") })
    end

    should "only find wiki links when searching for links without a wiki page or tag" do
      as(@user) { create(:wiki_page, title: "links", body: "[[Kantai Collection]] https://example.com topic #1") }

      get dtext_links_path(format: :json, search: { has_linked_wiki: "No", WikiPage: { title: "links" }})
      assert_equal(["kantai_collection"], response.parsed_body.pluck("link_target"))

      get dtext_links_path(format: :json, search: { has_linked_tag: "No", WikiPage: { title: "links" }})
      assert_equal(["kantai_collection"], response.parsed_body.pluck("link_target"))
    end

    should respond_to_search(has_linked_tag: "false").with { @pool.dtext_links + @forum.dtext_links }
    should respond_to_search(has_linked_wiki: "false").with { @wiki.dtext_links }

    should respond_to_search.with { @pool.dtext_links + @forum_with_post_link.dtext_links.reverse + @forum.dtext_links + @wiki.dtext_links }
    should respond_to_search(ForumPost: { topic: { min_level: 40 }}).with { [] }
    should respond_to_search(ForumPost: { topic: { min_level: 40 }}).as_user { create(:moderator_user) }.with { @secret_forum.dtext_links }

    should respond_to_search(model_type: "WikiPage").with { @wiki.dtext_links }
    should respond_to_search(model_type: "ForumPost").with { @forum_with_post_link.dtext_links.reverse + @forum.dtext_links }
    should respond_to_search(model_type: "Pool").with { @pool.dtext_links }
    should respond_to_search(link_type: "forum_post_link", link_target: -> { @forum.id.to_s }).with { @forum_with_post_link.dtext_links.forum_post_link }
    should respond_to_search(link_type: "forum_topic_link", link_target: -> { @forum.topic_id.to_s }).with { @forum_with_post_link.dtext_links.forum_topic_link }
    should respond_to_search(has_linked_tag: "true").with { @wiki.dtext_links }
    should respond_to_search(has_linked_wiki: "true").with { @pool.dtext_links + @forum.dtext_links }
    should respond_to_search(ForumPost: { topic: { title_matches: "blah" }}).with { @forum_with_post_link.dtext_links.reverse + @forum.dtext_links }
    should respond_to_search(ForumPost: { topic: { title_matches: "nah" }}).with { [] }
    should respond_to_search(model_type: "ForumPost", ForumPost: { topic: { title_matches: "blah" }}).with { @forum_with_post_link.dtext_links.reverse + @forum.dtext_links }
  end
end
