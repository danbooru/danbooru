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
