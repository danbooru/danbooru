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

    should "list wiki links with nothing left after the title is normalized" do
      create(:forum_post, body: "[[~]] [[_]] [[~~~]]")
      get dtext_links_path

      assert_response :success
      assert_select "a[href='/wiki_pages/~']", text: "~"
      assert_select "a[href='/wiki_pages/_']", text: "_"
      assert_select "a[href='/wiki_pages/~~']", text: "~~"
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
  end
end
