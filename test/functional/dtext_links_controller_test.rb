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

    should respond_to_search.with { @pool.dtext_links + @forum_with_post_link.dtext_links.reverse + @forum.dtext_links + @wiki.dtext_links + @wiki.versions.last.dtext_links }
    should respond_to_search(ForumPost: { topic: { min_level: 40 }}).with { [] }
    should respond_to_search(ForumPost: { topic: { min_level: 40 }}).as_user { create(:moderator_user) }.with { @secret_forum.dtext_links }

    should respond_to_search(model_type: "WikiPage").with { @wiki.dtext_links }
    should respond_to_search(model_type: "ForumPost").with { @forum_with_post_link.dtext_links.reverse + @forum.dtext_links }
    should respond_to_search(model_type: "Pool").with { @pool.dtext_links }
    should respond_to_search(link_type: "forum_post_link", link_target: -> { @forum.id.to_s }).with { @forum_with_post_link.dtext_links.forum_post_link }
    should respond_to_search(link_type: "forum_topic_link", link_target: -> { @forum.topic_id.to_s }).with { @forum_with_post_link.dtext_links.forum_topic_link }
    should respond_to_search(has_linked_tag: "true").with { @wiki.dtext_links + @wiki.versions.last.dtext_links }
    should respond_to_search(has_linked_wiki: "true").with { @pool.dtext_links + @forum.dtext_links }
    should respond_to_search(ForumPost: { topic: { title_matches: "blah" }}).with { @forum_with_post_link.dtext_links.reverse + @forum.dtext_links }
    should respond_to_search(ForumPost: { topic: { title_matches: "nah" }}).with { [] }

    context "for wiki page versions" do
      should "show the links" do
        wiki_version = @wiki.versions.last

        get dtext_links_path
        assert_response :success
        assert_select "a[href=?]", wiki_page_version_path(wiki_version), text: "wiki page version ##{wiki_version.id}"
      end
    end

    context "for comments" do
      setup do
        @comment = create(:comment, creator: @user, body: "[[comment link]]")
        @deleted_comment = create(:comment, creator: @user, body: "[[deleted comment link]]", is_deleted: true)
      end

      should "show the links" do
        get dtext_links_path

        assert_response :success
        assert_select "a[href='/wiki_pages/comment_link']"
      end

      should "hide links in deleted comments from regular users" do
        get dtext_links_path(search: { model_type: "Comment" }), as: :json
        assert_equal(["comment_link"], response.parsed_body.pluck("link_target"))

        get_auth dtext_links_path(search: { model_type: "Comment" }), @user, as: :json
        assert_equal(["comment_link"], response.parsed_body.pluck("link_target"))
      end

      should "show links in deleted comments to moderators" do
        get_auth dtext_links_path(search: { model_type: "Comment" }), @mod, as: :json
        assert_equal(%w[deleted_comment_link comment_link], response.parsed_body.pluck("link_target"))
      end

      should "not reveal links in deleted comments through tag searches" do
        create(:tag, name: "deleted_comment_link")

        get tags_path(search: { name: "deleted_comment_link", has_dtext_links: true }), as: :json
        assert_equal([], response.parsed_body)

        get tags_path(search: { name: "deleted_comment_link", dtext_links: { link_target: "deleted_comment_link" }}), as: :json
        assert_equal([], response.parsed_body)
      end
    end

    context "for dmails" do
      setup do
        create(:tag, name: "dmail_link")
        @dmail = create(:dmail, owner: @user, to: @user, body: "[[dmail link]]")
      end

      should "hide the links from everyone, including the dmail's owner" do
        get dtext_links_path(search: { link_target: "dmail_link" }), as: :json
        assert_equal([], response.parsed_body)

        get_auth dtext_links_path(search: { link_target: "dmail_link" }), @user, as: :json
        assert_equal([], response.parsed_body)

        get_auth dtext_links_path(search: { link_target: "dmail_link" }), @mod, as: :json
        assert_equal([], response.parsed_body)

        get_auth dtext_links_path(search: { model_type: "Dmail", model_id: @dmail.id }), @user, as: :json
        assert_equal([], response.parsed_body)

        get_auth dtext_links_path(search: { Dmail: { body: "[[dmail link]]" }}), @user, as: :json
        assert_equal([], response.parsed_body)
      end

      should "not reveal the links through tag searches" do
        get_auth tags_path(search: { name: "dmail_link", has_dtext_links: true }), @user, as: :json
        assert_equal([], response.parsed_body)

        get_auth tags_path(search: { name: "dmail_link", dtext_links: { Dmail: { body_ilike: "*dmail link*" }}}), @user, as: :json
        assert_equal([], response.parsed_body)
      end
    end
  end
end
