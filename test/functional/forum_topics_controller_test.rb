require "test_helper"

class ForumTopicsControllerTest < ActionDispatch::IntegrationTest
  def default_search_order(items)
    -> { items.each(&:reload).sort_by(&:updated_at).reverse }
  end

  context "The forum topics controller" do
    setup do
      @user = create(:user)
      @other_user = create(:user)
      @mod = create(:moderator_user)

      @forum_topic = create(:forum_topic, creator: @user, title: "my forum topic", original_post: build(:forum_post, creator: @user, topic: @forum_topic, body: "xxx"))
    end

    context "when the forum is disabled" do
      setup do
        Danbooru.config.stubs(:forum_enabled?).returns(false)
      end

      should "redirect HTML pages to the home page" do
        get forum_topics_path
        assert_redirected_to root_path

        get forum_topic_path(@forum_topic)
        assert_redirected_to root_path
      end

      should "still allow API requests" do
        get forum_topic_path(@forum_topic), as: :json

        assert_response :success
        assert_equal(@forum_topic.id, response.parsed_body["id"])
      end
    end

    context "for a level restricted topic" do
      setup do
        @forum_topic.update(min_level: User::Levels::MODERATOR, updater: @mod)
      end

      should "not allow users to see the topic" do
        get_auth forum_topic_path(@forum_topic), @user
        assert_response 403
      end

      should "not bump the forum for users without access" do
        @gold_user = create(:gold_user)

        # An open topic should bump...
        @open_topic = create(:forum_topic, creator: @gold_user)
        assert_equal(true, @gold_user.reload.has_forum_been_updated?)

        # Marking it as read should clear it...
        post_auth mark_all_as_read_forum_topics_path, @gold_user
        assert_redirected_to(forum_topics_path)
        assert_equal(false, @gold_user.reload.has_forum_been_updated?)

        # Then adding an unread private topic should not bump.
        create(:forum_post, topic: @forum_topic, creator: @mod)
        assert_equal(false, @gold_user.reload.has_forum_been_updated?)
      end
    end

    context "show action" do
      should "show the topic and its posts" do
        get forum_topic_path(@forum_topic)

        assert_response :success
        assert_select "h1", text: /my forum topic/
        assert_select ".forum-post", text: /xxx/
      end

      should "say when the topic is private, deleted, or locked" do
        topic = create(:mod_up_forum_topic, creator: @mod, is_locked: true, original_post: build(:forum_post, creator: @mod))
        topic.update!(is_deleted: true)

        get_auth forum_topic_path(topic), @mod
        assert_response :success
        assert_select "h1", text: /\(moderator\+ only\)\s+\(deleted\)/
        assert_select ".notice", text: /This topic has been locked/

        get_auth forum_topic_path(@forum_topic), @mod
        assert_response :success
        assert_select "h1", text: /only|deleted/, count: 0
        assert_select ".notice", text: /This topic has been locked/, count: 0
      end

      should "not show the Mark all as read link" do
        get_auth forum_topic_path(@forum_topic), @user

        assert_response :success
        assert_select "#subnav-mark-all-as-read", count: 0
      end

      should "show backlinks to forum posts that link to a post in the topic" do
        target_post = @forum_topic.original_post
        same_topic_reply = as(@other_user) { create(:forum_post, topic: @forum_topic, body: "Replying to forum ##{target_post.id}") }
        other_topic_post = as(@other_user) { create(:forum_post, body: "Cross-referencing forum ##{target_post.id}") }
        topic_linking_post = as(@other_user) { create(:forum_post, body: "Linking to topic ##{@forum_topic.id}") }
        paged_topic_linking_post = as(@other_user) { create(:forum_post, body: "Linking to topic ##{@forum_topic.id}/p2") }
        private_topic = create(:mod_up_forum_topic)
        private_post = as(@mod) { create(:forum_post, topic: private_topic, body: "Secret link to forum ##{target_post.id}") }

        get forum_topic_path(@forum_topic)
        assert_response :success
        assert_select "#forum_post_#{target_post.id} .forum-post-backlinks a[href=?]", forum_post_path(same_topic_reply), text: "forum ##{same_topic_reply.id}"
        assert_select "#forum_post_#{target_post.id} .forum-post-backlinks a[href=?]", forum_topic_path(other_topic_post.topic), text: "topic ##{other_topic_post.topic_id}"
        assert_select "#forum_post_#{target_post.id} .forum-post-backlinks a[href=?]", forum_topic_path(topic_linking_post.topic), text: "topic ##{topic_linking_post.topic_id}"
        assert_select "#forum_post_#{target_post.id} .forum-post-backlinks a[href=?]", forum_topic_path(paged_topic_linking_post.topic), text: "topic ##{paged_topic_linking_post.topic_id}"
        assert_select "#forum_post_#{target_post.id} .forum-post-backlinks a[href=?]", forum_topic_path(private_post.topic), count: 0

        get_auth forum_topic_path(@forum_topic), @mod
        assert_response :success
        assert_select "#forum_post_#{target_post.id} .forum-post-backlinks a[href=?]", forum_topic_path(private_post.topic), text: "topic ##{private_post.topic_id}"
      end

      should "list up to 11 replies to a forum post, and the newest 10 when there are more" do
        original_post = @forum_topic.original_post
        replies = create_list(:forum_post, 11, topic: @forum_topic, body: "forum ##{original_post.id}") # rubocop:disable FactoryBot/ExcessiveCreateList

        get forum_topic_path(@forum_topic)
        assert_response :success
        assert_equal(replies.reverse.map { |reply| "forum ##{reply.id}" }, css_select("#forum_post_#{original_post.id} .forum-post-backlinks a").map(&:text))

        replies << create(:forum_post, topic: @forum_topic, body: "forum ##{original_post.id}")

        get forum_topic_path(@forum_topic)
        assert_response :success
        assert_equal([*replies.last(10).reverse.map { |reply| "forum ##{reply.id}" }, "and 2 more"], css_select("#forum_post_#{original_post.id} .forum-post-backlinks a").map(&:text))
      end

      should "show the links to mark the topic as unread and to ignore it" do
        get_auth forum_topic_path(@forum_topic), @user

        assert_response :success
        assert_select "a[href=?]", forum_topic_visit_path(@forum_topic, forum_topic_visit: { status: "unread" }), text: "Mark as unread"
        assert_select "a[href=?]", forum_topic_visit_path(@forum_topic, forum_topic_visit: { status: "ignored" }), text: "Ignore"
      end

      should "show the link to unignore an ignored topic" do
        create(:forum_topic_visit, user: @user, forum_topic: @forum_topic, last_read_at: 1.day.ago, status: :ignored)

        get_auth forum_topic_path(@forum_topic), @user

        assert_response :success
        assert_select "a[href=?]", forum_topic_visit_path(@forum_topic, forum_topic_visit: { status: "normal" }), text: "Unignore"
        assert_select "a", text: "Ignore", count: 0
        assert_select "a", text: "Mark as unread", count: 0
      end

      should "only keep the page param in the reply links for anonymous users" do
        get forum_topic_path(@forum_topic, page: 1, q: "touhou")

        assert_response :success
        assert_select ".forum-post a[href=?]", login_path(url: forum_topic_path(@forum_topic, page: 1)), text: "Reply"
      end

      should "leave invalid page params out of the reply links for anonymous users" do
        get forum_topic_path(@forum_topic, page: "1#{"x" * 200}")

        assert_response :success
        assert_select ".forum-post a[href=?]", login_path(url: forum_topic_path(@forum_topic)), text: "Reply"
      end

      should "show old posts that are over the line limit in full" do
        forum_post = as(@user) { create(:forum_post, creator: @user, topic: @forum_topic) }
        forum_post.update_columns(body: "#{"a\n\n" * 1000}too long")
        get forum_topic_path(@forum_topic)

        assert_response :success
        assert_select "#forum_post_#{forum_post.id} .prose p", count: 1001
        assert_select "#forum_post_#{forum_post.id} .prose p", text: "too long", count: 1
      end

      should "not show more than 200 posts per page" do
        as(@user) { create_list(:forum_post, 200, creator: @user, topic: @forum_topic) }

        get forum_topic_path(@forum_topic, limit: 1000)
        assert_response :success
        assert_select "article.forum-post", count: 200

        get forum_topic_path(@forum_topic, limit: 1000, page: 2)
        assert_response :success
        assert_select "article.forum-post", count: 1
      end

      should "show cancel buttons on the inline forum post forms" do
        as(@user) { create(:forum_post, creator: @user, topic: @forum_topic) }
        get_auth forum_topic_path(@forum_topic), @user

        assert_response :success
        assert_select "#topic-response button[name=cancel]", text: "Cancel"
        assert_select ".edit_forum_topic button[name=cancel]", text: "Cancel"
        assert_select ".edit_forum_post button[name=cancel]", text: "Cancel"
      end

      should "not show the approve button to a moderator for a rejected BUR that requires an admin" do
        create(:tag, name: "small_tag", post_count: 1)
        create(:tag, name: "big_tag_a", post_count: 10_000)
        create(:tag, name: "big_tag_b", post_count: 10_000)
        pending_bur = create(:bulk_update_request, forum_topic: @forum_topic, script: "category small_tag -> artist")
        rejected_bur = create(:bulk_update_request, forum_topic: @forum_topic, script: "alias big_tag_a -> big_tag_b")
        rejected_bur.reject!

        get_auth forum_topic_path(@forum_topic), @mod

        assert_response :success
        assert_select "#approve_bulk_update_request_link_#{pending_bur.id}", count: 1
        assert_select "#approve_bulk_update_request_link_#{rejected_bur.id}", count: 0
      end

      should "show the approve button to a moderator for a rejected BUR they can approve" do
        create(:tag, name: "small_tag_a", post_count: 1)
        create(:tag, name: "small_tag_b", post_count: 1)
        create(:tag, name: "big_tag", post_count: 10_000)
        pending_bur = create(:bulk_update_request, forum_topic: @forum_topic, script: "category big_tag -> artist")
        rejected_bur = create(:bulk_update_request, forum_topic: @forum_topic, script: "alias small_tag_a -> small_tag_b")
        rejected_bur.reject!

        get_auth forum_topic_path(@forum_topic), @mod

        assert_response :success
        assert_select "#approve_bulk_update_request_link_#{pending_bur.id}", count: 0
        assert_select "#approve_bulk_update_request_link_#{rejected_bur.id}", count: 1
      end

      should "record a topic visit for html requests" do
        get_auth forum_topic_path(@forum_topic), @user
        @user.reload
        assert_operator(@user.last_forum_read_at, :>, 1.minute.ago)
      end

      should "not record a topic visit for non-html requests" do
        get_auth forum_topic_path(@forum_topic), @user, params: { format: :json }
        @user.reload
        assert_equal(Time.zone.parse("1960-01-01"), @user.last_forum_read_at)
      end

      should "show the posts in the atom feed" do
        get forum_topic_path(@forum_topic), params: { format: :atom }

        assert_response :success
        assert_select "feed > title", text: /my forum topic/
        assert_select "entry content", text: /xxx/
      end

      should "use full URLs for links in the atom feed" do
        @forum_topic.original_post.update!(body: 'post #1 "posts":/posts "x"://example.com')
        get forum_topic_path(@forum_topic), params: { format: :atom }

        links = Nokogiri::HTML5.fragment(response.parsed_body.at_css("entry content").text).css("a.dtext-link").pluck("href")
        assert_equal([post_url(1), posts_url, "http://example.com"], links)
      end

      should "list the newest posts first in the atom feed" do
        create(:forum_post, topic: @forum_topic, creator: @user, body: "first reply")
        create(:forum_post, topic: @forum_topic, creator: @user, body: "second reply")
        get forum_topic_path(@forum_topic), params: { format: :atom }

        assert_response :success
        assert_equal(["second reply", "first reply", "xxx"], response.parsed_body.css("entry content").map { |content| Nokogiri::HTML5.fragment(content.text).text.strip })
      end

      should "list the newest posts in the atom feed when there are more posts than the limit" do
        create(:forum_post, topic: @forum_topic, body: "first reply")
        create(:forum_post, topic: @forum_topic, body: "second reply")
        create(:forum_post, topic: @forum_topic, body: "third reply")
        get forum_topic_path(@forum_topic, format: :atom, limit: 2)

        assert_response :success
        assert_equal(["third reply", "second reply"], response.parsed_body.css("entry content").map { |content| Nokogiri::HTML5.fragment(content.text).text.strip })
      end

      should "not show deleted forum posts in the atom feed to users who can't see them" do
        create(:forum_post, topic: @forum_topic, creator: @other_user, body: "secret deleted reply", is_deleted: true)

        get_auth forum_topic_path(@forum_topic), @user, params: { format: :atom }
        assert_response :success
        assert_not_includes(response.body, "secret deleted reply")

        get_auth forum_topic_path(@forum_topic), @mod, params: { format: :atom }
        assert_includes(response.body, "secret deleted reply")
      end

      should "not show a deleted original post in the page description to users who can't see it" do
        @forum_topic.original_post.update!(body: "secret deleted op")
        @forum_topic.update!(is_deleted: true, updater: @mod)

        get_auth forum_topic_path(@forum_topic), @user
        assert_response :success
        assert_select "meta[name=description][content*='secret deleted op']", count: 0

        get_auth forum_topic_path(@forum_topic), @mod
        assert_select "meta[name=description][content*='secret deleted op']", count: 1
      end

      should "raise an error if the user doesn't have permission to view the topic" do
        @forum_topic.update(min_level: User::Levels::ADMIN, updater: @user)
        get_auth forum_topic_path(@forum_topic), @user

        assert_response 403
      end

      should "let members reply to a topic that isn't deleted" do
        get_auth forum_topic_path(@forum_topic), @user

        assert_response :success
        assert_select "#new-response-link"
        assert_select "#topic-response form"
        assert_select "a", text: "Reply"
      end

      should "let moderators lock a topic with more than one page from the first page" do
        Danbooru.config.stubs(:posts_per_page).returns(2)
        create_list(:forum_post, 2, topic: @forum_topic)
        get_auth forum_topic_path(@forum_topic), @mod

        assert_response :success
        assert_select "a[data-method=put]", text: "Lock", count: 1
      end
    end

    context "index action" do
      setup do
        @sticky_topic = create(:forum_topic, is_sticky: true, creator: @user, original_post: build(:forum_post, creator: @user))
        @other_topic = create(:forum_topic, creator: @user, original_post: build(:forum_post, creator: @user))
        @mod_topic = create(:forum_topic, creator: @mod, min_level: User::Levels::MODERATOR, original_post: build(:forum_post, creator: @user))
        create(:bulk_update_request, user: @mod, forum_topic: @forum_topic)
        create(:tag_alias, forum_topic: @other_topic)
      end

      should "return 422 for true/false params that aren't true or false" do
        get forum_topics_path, params: { search: { is_private: "abc" }}, as: :json
        assert_response 422
        assert_equal("is_private must be true or false", response.parsed_body["message"])

        get forum_topics_path, params: { search: { is_read: "abc" }}, as: :json
        assert_response 422

        get forum_topics_path, params: { search: { is_ignored: "abc" }}, as: :json
        assert_response 422
      end

      should "list public forum topics for members" do
        get forum_topics_path

        assert_response :success
        assert_select "a.forum-post-link", count: 1, text: @sticky_topic.title
        assert_select "a.forum-post-link", count: 1, text: @other_topic.title
      end

      should "show which topics are stickied, locked, deleted, or private" do
        @other_topic.update!(is_locked: true)
        @mod_topic.update!(is_deleted: true)

        get_auth forum_topics_path(search: { is_deleted: "false" }), @mod
        assert_response :success
        assert_select "#forum-topic-#{@sticky_topic.id} .topic-status.stickied"
        assert_select "#forum-topic-#{@sticky_topic.id} .topic-status.locked", count: 0
        assert_select "#forum-topic-#{@other_topic.id} .topic-status.locked"
        assert_select "#forum-topic-#{@other_topic.id} .topic-status.deleted", count: 0

        get_auth forum_topics_path(search: { is_deleted: "true" }), @mod
        assert_response :success
        assert_select "#forum-topic-#{@mod_topic.id} .topic-status.deleted"
        assert_select "#forum-topic-#{@mod_topic.id} .topic-status.private[title='Moderator only']"
      end

      should "show the status of each topic's bulk update requests" do
        approved_topic = create(:forum_topic, category: "Tags", creator: @user, original_post: build(:forum_post, creator: @user))
        rejected_topic = create(:forum_topic, category: "Tags", creator: @user, original_post: build(:forum_post, creator: @user))
        create(:bulk_update_request, forum_topic: approved_topic, status: "approved", approver: @mod)
        create(:bulk_update_request, forum_topic: rejected_topic, status: "rejected")

        get forum_topics_path
        assert_response :success
        assert_select "#forum-topic-#{@forum_topic.id} .topic-status.pending", text: /1\s+pending/
        assert_select "#forum-topic-#{approved_topic.id} .topic-status.approved", text: /approved/
        assert_select "#forum-topic-#{rejected_topic.id} .topic-status.rejected", text: /rejected/
      end

      should "link to the last page of topics with more than one page" do
        Danbooru.config.stubs(:posts_per_page).returns(2)
        create_list(:forum_post, 2, topic: @other_topic, creator: @user)

        get forum_topics_path
        assert_response :success
        assert_select "a.last-page", count: 1
        assert_select "a.last-page[href='#{forum_topic_path(@other_topic, page: 2)}']", text: "page 2"
      end

      should "list stickied topics first" do
        @sticky_topic.update_columns(updated_at: 1.year.ago) # rubocop:disable Rails/SkipsModelValidations
        get forum_topics_path

        assert_response :success
        assert_select "tbody tr:first-child a.forum-post-link[href='#{forum_topic_path(@sticky_topic)}']"
      end

      should "not list stickied topics first for JSON responses" do
        get forum_topics_path, params: { format: :json }
        assert_equal([@forum_topic, @other_topic, @sticky_topic].map(&:id), response.parsed_body.pluck(:id))
      end

      should "not fail when the search param isn't a hash" do
        get forum_topics_path, params: { search: "foo", format: :json }
        assert_response :success

        get forum_topics_path, params: { search: "foo", title_matches: @other_topic.title, format: :json }
        assert_response :success
        assert_equal([@other_topic.id], response.parsed_body.pluck(:id))
      end

      should "list the topics in the atom feed" do
        get forum_topics_path, params: { format: :atom }

        assert_response :success
        assert_select "entry title", text: /my forum topic/
      end

      should "search by the title param" do
        get forum_topics_path, params: { title: @other_topic.title, format: :json }

        assert_response :success
        assert_equal([@other_topic.id], response.parsed_body.pluck(:id))
      end

      should "use full URLs for links in the atom feed of topics" do
        @forum_topic.original_post.update!(body: 'post #1 "posts":/posts "x"://example.com')
        get forum_topics_path, params: { format: :atom }

        links = Nokogiri::HTML5.fragment(response.parsed_body.at_css("entry content").text).css("a.dtext-link").pluck("href")
        assert_equal([post_url(1), posts_url, "http://example.com"], links)
      end

      should "render the atom feed when a topic has no forum posts" do
        ForumPost.where(topic: @other_topic).delete_all

        get forum_topics_path, params: { format: :atom }
        assert_response :success
        assert_includes(response.parsed_body.css("entry title").map(&:text), "[#{@other_topic.category}] #{@other_topic.title}")
      end

      should "not show a deleted original post in the atom feed to users who can't see it" do
        @other_topic.original_post.update!(body: "secret deleted op")
        @other_topic.update!(is_deleted: true, updater: @mod)

        get_auth forum_topics_path, @user, params: { format: :atom }
        assert_response :success
        assert_not_includes(response.body, "secret deleted op")

        get_auth forum_topics_path, @mod, params: { format: :atom }
        assert_includes(response.body, "secret deleted op")
      end

      should "render for a sitemap" do
        get forum_topics_path(format: :sitemap)
        assert_response :success
        assert_equal(ForumTopic.visible(User.anonymous).count, response.parsed_body.css("urlset url loc").size)
      end

      should "not show deleted topics for HTML responses by default" do
        create(:forum_topic, is_deleted: true)
        get forum_topics_path

        assert_response :success
        assert_select 'tr[data-is-deleted="true"]', count: 0
        assert_select 'tr[data-is-deleted="false"]', count: 3
      end

      context "with private topics" do
        should "not show private topics to unprivileged users" do
          @other_topic.update!(min_level: User::Levels::MODERATOR, updater: @user)
          get forum_topics_path

          assert_response :success
          assert_select "a.forum-post-link", count: 1, text: @sticky_topic.title
          assert_select "a.forum-post-link", count: 0, text: @other_topic.title
        end

        should "show private topics to privileged users" do
          @other_topic.update!(min_level: User::Levels::MODERATOR, updater: @user)
          get_auth forum_topics_path, @mod

          assert_response :success
          assert_select "a.forum-post-link", count: 1, text: @sticky_topic.title
          assert_select "a.forum-post-link", count: 1, text: @other_topic.title
        end
      end

      context "with search conditions" do
        context "as a user" do
          forum_topics = respond_to_search.as_user { @user }

          should forum_topics.search_params.with { [@sticky_topic, @other_topic, @forum_topic].reverse }
          should forum_topics.search_params(order: "id").with { [@other_topic, @sticky_topic, @forum_topic] }
          should forum_topics.search_params(title_matches: "forum").with { @forum_topic }
          should forum_topics.search_params(title_matches: "bababa").with { [] }
          should forum_topics.search_params(is_sticky: "true").with { @sticky_topic }
          should forum_topics.search_params(category: "General").with { [@forum_topic, @other_topic, @sticky_topic] }
          should forum_topics.search_params(category: "general").with { [@forum_topic, @other_topic, @sticky_topic] }
          should forum_topics.search_params(category: "Tags").with { [] }
          should forum_topics.search_params(category_id: "0").with { [@forum_topic, @other_topic, @sticky_topic] }
          should forum_topics.search_params(is_private: "true").with { [] }
          should forum_topics.search_params(is_private: "false").with { [@forum_topic, @other_topic, @sticky_topic] }
          should forum_topics.search_params(min_level: "None").with { [@forum_topic, @other_topic, @sticky_topic] }
          should forum_topics.search_params(min_level: "none").with { [@forum_topic, @other_topic, @sticky_topic] }
          should forum_topics.search_params(min_level: "0").with { [@forum_topic, @other_topic, @sticky_topic] }
          should forum_topics.search_params(min_level: "Member").with { [] }
          should forum_topics.search_params(min_level: "Moderator").with { [] }
          should forum_topics.search_params(min_level_id: "<10").with { [@forum_topic, @other_topic, @sticky_topic] }

          should forum_topics.search_params(forum_posts: { body_matches: "xxx" }).with { @forum_topic }
          should forum_topics.search_params(has_bulk_update_requests: "true").with { @forum_topic }
          should forum_topics.search_params(has_tag_aliases: "true").with { @other_topic }
          should forum_topics.search_params(creator_name: -> { @mod.name }).with { [] }
        end

        context "as a moderator" do
          forum_topics = respond_to_search.as_user { @mod }

          should forum_topics.search_params.with { [@sticky_topic, @other_topic, @mod_topic, @forum_topic].reverse }
          should forum_topics.search_params(is_private: "false").with { [@forum_topic, @other_topic, @sticky_topic] }
          should forum_topics.search_params(is_private: "true").with { [@mod_topic] }
          should forum_topics.search_params(min_level: "None").with { [@forum_topic, @other_topic, @sticky_topic] }
          should forum_topics.search_params(min_level: "Member").with { [] }
          should forum_topics.search_params(min_level: "Moderator").with { [@mod_topic] }
          should forum_topics.search_params(min_level: "0").with { [@forum_topic, @other_topic, @sticky_topic] }
          should forum_topics.search_params(min_level: User::Levels::MODERATOR.to_s).with { [@mod_topic] }
          should forum_topics.search_params(min_level_id: ">0").with { [@mod_topic] }
          should forum_topics.search_params(creator_name: -> { @mod.name }).with { [@mod_topic] }
        end
      end

      context "when listing topics" do
        should "always show topics as read for anonymous users" do
          get forum_topics_path
          assert_select 'tr[data-is-read="false"]', count: 0
        end

        should "show topics as read after viewing them" do
          get_auth forum_topics_path, @user
          assert_response :success
          assert_select 'tr[data-is-read="false"]', count: 3

          get_auth forum_topic_path(@forum_topic.id), @user
          assert_response :success

          get_auth forum_topics_path, @user
          assert_response :success
        end

        should "show topics as read after marking all as read" do
          get_auth forum_topics_path, @user
          assert_response :success
          assert_select 'tr[data-is-read="false"]', count: 3

          post_auth mark_all_as_read_forum_topics_path, @user
          assert_response 302

          get_auth forum_topics_path, @user
          assert_response :success
          assert_select 'tr[data-is-read="false"]', count: 0
        end

        should "show topics on page 2 as read after marking all as read" do
          get_auth forum_topics_path(page: 2, limit: 1), @user
          assert_response :success
          assert_select 'tr[data-is-read="false"]', count: 1

          post_auth mark_all_as_read_forum_topics_path, @user
          assert_response 302

          get_auth forum_topics_path(page: 2, limit: 1), @user
          assert_response :success
          assert_select 'tr[data-is-read="false"]', count: 0
        end

        should "show the number of pending BURs in the topic's status" do
          create_list(:bulk_update_request, 2, forum_topic: @other_topic)
          create(:bulk_update_request, forum_topic: @other_topic, status: "rejected")

          get forum_topics_path

          assert_response :success
          assert_select "tr[data-id='#{@other_topic.id}'] a.topic-status.pending", text: /\A\s*2\s+pending\s*\z/
        end

        should "label the same topics as new that a search for unread topics finds" do
          @user.update!(last_forum_read_at: 1.week.ago)
          recent_topics = [@forum_topic, @sticky_topic, @other_topic]
          old_topic = travel_to(1.month.ago) { create(:forum_topic) }
          marked_unread_topic = travel_to(1.month.ago) { create(:forum_topic) }
          new_topic = create(:forum_topic)
          read_topic = create(:forum_topic)
          ignored_topic = travel_to(1.day.ago) { create(:forum_topic) }
          create(:forum_topic_visit, user: @user, forum_topic: marked_unread_topic, last_read_at: marked_unread_topic.updated_at, status: :unread)
          create(:forum_topic_visit, user: @user, forum_topic: read_topic, last_read_at: read_topic.updated_at)
          create(:forum_topic_visit, user: @user, forum_topic: ignored_topic, last_read_at: 1.month.ago, status: :ignored)

          get_auth forum_topics_path, @user
          assert_equal([*recent_topics, old_topic, marked_unread_topic, new_topic, read_topic, ignored_topic].map(&:id).sort, css_select("tr[data-id]").map { it["data-id"].to_i }.sort)
          assert_equal([*recent_topics, marked_unread_topic, new_topic].map(&:id).sort, css_select("tr[data-id]:has(.topic-status.new)").map { it["data-id"].to_i }.sort)

          get_auth forum_topics_path(search: { is_read: "false" }, format: :json), @user
          assert_equal([*recent_topics, marked_unread_topic, new_topic].map(&:id).sort, response.parsed_body.pluck("id").sort)
        end

        should "keep a topic marked as unread new after the user reads every other topic" do
          user = create(:gold_user, last_forum_read_at: 1.week.ago)
          get_auth forum_topic_path(@forum_topic), user
          put_auth forum_topic_visit_path(@forum_topic), user, params: { forum_topic_visit: { status: "unread" }}

          travel(1.hour) do
            get_auth forum_topic_path(@sticky_topic), user
            get_auth forum_topic_path(@other_topic), user
            get_auth forum_topics_path, user
          end

          assert_equal([@forum_topic.id], css_select("tr[data-id]:has(.topic-status.new)").map { it["data-id"].to_i })
          assert_select "#nav-forum.forum-updated", count: 1
        end

        should "show ignored topics as read and label them as ignored" do
          create(:forum_topic_visit, user: @user, forum_topic: @other_topic, last_read_at: 1.day.ago, status: :ignored)

          get_auth forum_topics_path, @user

          assert_response :success
          assert_select "tr[data-id='#{@other_topic.id}'][data-is-read='true']", count: 1
          assert_select "tr[data-id='#{@other_topic.id}'] a.topic-status.ignored", count: 1
          assert_select "a.topic-status.ignored", count: 1
        end

        should "list only ignored topics when searching for ignored topics" do
          create(:forum_topic_visit, user: @user, forum_topic: @other_topic, last_read_at: 1.day.ago, status: :ignored)

          get_auth forum_topics_path(search: { is_ignored: "true" }), @user, as: :json

          assert_response :success
          assert_equal([@other_topic.id], response.parsed_body.pluck("id"))
        end

        should "not list ignored topics when searching for topics that aren't ignored" do
          create(:forum_topic_visit, user: @user, forum_topic: @other_topic, last_read_at: 1.day.ago, status: :ignored)

          get_auth forum_topics_path(search: { is_ignored: "false" }), @user, as: :json

          assert_response :success
          assert_equal([@forum_topic.id, @sticky_topic.id], response.parsed_body.pluck("id"))
        end

        should "search for read and unread topics" do
          @sticky_topic.reload.mark_as_read!(@user)

          get_auth forum_topics_path(search: { is_read: "true" }), @user, as: :json
          assert_equal([@sticky_topic.id], response.parsed_body.pluck("id"))

          get_auth forum_topics_path(search: { is_read: "false" }), @user, as: :json
          assert_equal([@forum_topic.id, @other_topic.id], response.parsed_body.pluck("id"))
        end

        should "combine the read and unread searches with other filters" do
          user = create(:user)
          apple = create(:forum_topic, title: "apple")
          create(:forum_topic, title: "banana")

          get_auth forum_topics_path(search: { is_read: "false", title: "apple" }), user, as: :json
          assert_equal([apple.id], response.parsed_body.pluck("id"))

          user.update!(last_forum_read_at: 1.day.from_now)

          get_auth forum_topics_path(search: { is_read: "true", title: "apple" }), user, as: :json
          assert_equal([apple.id], response.parsed_body.pluck("id"))
        end

        should "search by the status of the topic's bulk update requests" do
          approved_topic = create(:forum_topic, category: "Tags", creator: @user, original_post: build(:forum_post, creator: @user))
          rejected_topic = create(:forum_topic, category: "Tags", creator: @user, original_post: build(:forum_post, creator: @user))
          create(:bulk_update_request, forum_topic: approved_topic, status: "approved", approver: @mod)
          create(:bulk_update_request, forum_topic: rejected_topic, status: "rejected")

          get_auth forum_topics_path(search: { status: "pending" }), @user, as: :json
          assert_equal([@forum_topic.id], response.parsed_body.pluck("id"))

          get_auth forum_topics_path(search: { status: "approved" }), @user, as: :json
          assert_equal([approved_topic.id], response.parsed_body.pluck("id"))

          get_auth forum_topics_path(search: { status: "rejected" }), @user, as: :json
          assert_equal([rejected_topic.id], response.parsed_body.pluck("id"))

          get_auth forum_topics_path(search: { status: "foo" }), @user, as: :json
          assert_equal([], response.parsed_body.pluck("id"))

          get_auth forum_topics_path(search: { status: "Approved" }), @user, as: :json
          assert_equal([approved_topic.id], response.parsed_body.pluck("id"))

          get_auth forum_topics_path(search: { status: "approved,rejected,foo" }), @user, as: :json
          assert_equal([approved_topic.id, rejected_topic.id].sort, response.parsed_body.pluck("id").sort)
        end

        should "keep ignored topics ignored after marking all as read" do
          visit = create(:forum_topic_visit, user: @user, forum_topic: @other_topic, last_read_at: 1.day.ago, status: :ignored)

          post_auth mark_all_as_read_forum_topics_path, @user

          assert_equal("ignored", visit.reload.status)
        end

        should "show topics marked as unread as read after marking all as read" do
          user = create(:user, last_forum_read_at: 1.year.ago)
          topic = create(:forum_topic)
          login_as(user)

          get forum_topic_path(topic)
          put forum_topic_visit_path(topic), params: { forum_topic_visit: { status: "unread" }}
          get forum_topics_path
          assert_select "tr[data-id='#{topic.id}'][data-is-read='false']", count: 1

          post mark_all_as_read_forum_topics_path
          assert_redirected_to forum_topics_path
          get forum_topics_path
          assert_select "tr[data-id='#{topic.id}'][data-is-read='true']", count: 1
        end
      end

      should "highlight Forum on the forum page" do
        get forum_topics_path

        assert_response :success
        assert_select "#main-menu a.current", text: "Forum", count: 1
        assert_select "#main-menu a.current", count: 1
      end

      should "find approved and rejected topics while a request without a topic is pending" do
        approver = create(:admin_user)
        approved_topic = create(:forum_topic, category: "Tags")
        rejected_topic = create(:forum_topic, category: "Tags")
        create(:bulk_update_request, forum_topic: approved_topic, status: "approved", approver: approver)
        create(:bulk_update_request, forum_topic: rejected_topic, status: "rejected")
        create(:bulk_update_request, status: "pending").update!(forum_topic: nil, forum_post: nil)

        get forum_topics_path(search: { status: "approved" }), as: :json
        assert_response :success
        assert_equal([approved_topic.id], response.parsed_body.pluck("id"))

        get forum_topics_path(search: { status: "rejected" }), as: :json
        assert_response :success
        assert_equal([rejected_topic.id], response.parsed_body.pluck("id"))
      end

      should "show topics with no posts on the forum pages and feeds" do
        topic = create(:forum_topic, title: "empty topic")
        assert_nil(topic.original_post)

        get forum_topics_path
        assert_response :success
        assert_select "a[href='#{forum_topic_path(topic)}']", text: "empty topic"

        get forum_topics_path(format: :atom)
        assert_response :success
        assert_select "entry > title", text: "[General] empty topic"

        get forum_topic_path(topic)
        assert_response :success
        assert_select "h1", text: "empty topic"
        assert_select ".forum-post", count: 0

        get forum_topic_path(topic, format: :atom)
        assert_response :success
        assert_select "feed > title", text: "empty topic"
        assert_select "entry", count: 0
      end

      should "link to the page with the newest reply when earlier replies are deleted" do
        Danbooru.config.stubs(:posts_per_page).returns(2)
        topic = create(:forum_topic, creator: @user, original_post: build(:forum_post, creator: @user))
        replies = create_list(:forum_post, 4, topic: topic, creator: @user)
        delete_auth forum_post_path(replies.first), @mod
        delete_auth forum_post_path(replies.second), @mod
        assert_equal([true, true, false, false], replies.map { |reply| reply.reload.is_deleted? })

        get_auth forum_topics_path, @other_user
        assert_select "a.last-page[href='#{forum_topic_path(topic, page: 3)}']", text: "page 3", count: 1

        get_auth forum_topic_path(topic, page: 3), @other_user
        assert_response :success
        assert_select "#forum_post_#{replies.last.id}", count: 1
      end
    end

    context "edit action" do
      should "render if the editor is the creator of the topic" do
        get_auth edit_forum_topic_path(@forum_topic), @user

        assert_response :success
        assert_select "input[name='forum_topic[title]'][value='#{@forum_topic.title}']"
        assert_select "input[name='forum_topic[is_sticky]']", count: 0
      end

      should "render if the editor is a moderator" do
        get_auth edit_forum_topic_path(@forum_topic), @mod

        assert_response :success
        assert_select "input[name='forum_topic[title]'][value='#{@forum_topic.title}']"
        assert_select "input[type=checkbox][name='forum_topic[is_sticky]']"
      end

      should "fail if the editor is not the creator of the topic and is not a moderator" do
        get_auth edit_forum_topic_path(@forum_topic), @other_user
        assert_response(403)
      end

      should "show a topic's current level, sticky, and locked settings to moderators" do
        topic = create(:mod_up_forum_topic, is_sticky: true, is_locked: true)

        get_auth edit_forum_topic_path(topic), create(:admin_user)

        assert_response :success
        assert_select "select[name='forum_topic[min_level]'] option[selected][value='Moderator']", count: 1
        assert_select "input[type=checkbox][name='forum_topic[is_sticky]'][checked]"
        assert_select "input[type=checkbox][name='forum_topic[is_locked]'][checked]"
      end
    end

    context "new action" do
      should "render" do
        get_auth new_forum_topic_path, @user
        assert_response :success
        assert_select "select[name='forum_topic[category]'] option[value='Contests']", count: 0
      end

      should "show the Contests category option to moderators" do
        get_auth new_forum_topic_path, @mod
        assert_response :success
        assert_select "select[name='forum_topic[category]'] option[value='Contests']", count: 1
      end
    end

    context "create action" do
      should "return an error for a missing title" do
        assert_no_difference(["ForumPost.count", "ForumTopic.count"]) do
          post_auth forum_topics_path, @user, params: { forum_topic: { original_post_attributes: { body: "xaxaxa" }}}, as: :json
        end

        assert_response 422
      end

      should "return an error for a missing original post" do
        assert_no_difference(["ForumPost.count", "ForumTopic.count"]) do
          post_auth forum_topics_path, @user, params: { forum_topic: { title: "bababa" }}, as: :json
        end

        assert_response 422
      end

      should "return an error for an empty original post" do
        assert_no_difference(["ForumPost.count", "ForumTopic.count"]) do
          post_auth forum_topics_path, @user, params: { forum_topic: { title: "bababa", original_post_attributes: {}}}, as: :json
        end

        assert_response 422
      end

      should "create a new forum topic and post" do
        assert_difference(["ForumPost.count", "ForumTopic.count"], 1) do
          post_auth forum_topics_path, @user, params: { forum_topic: { title: "bababa", original_post_attributes: { body: "xaxaxa" }}}
        end

        forum_topic = ForumTopic.last
        assert_redirected_to(forum_topic_path(forum_topic))
        assert_equal(@user, forum_topic.creator)
        assert_equal(@user, forum_topic.updater)
        assert_equal(@user, forum_topic.original_post.creator)
        assert_equal(@user, forum_topic.original_post.updater)
      end

      should "not create a topic when the user's mention limit is exhausted" do
        Danbooru.config.stubs(:rate_limits_enabled?).returns(true)
        @user2 = create(:user)
        RateLimit.create!(action: "mentions", key: @user.cache_key, points: 0, limited: false)

        assert_no_difference(["ForumPost.count", "ForumTopic.count", "Dmail.count"]) do
          post_auth forum_topics_path, @user, params: { forum_topic: { title: "test", original_post_attributes: { body: "hi @#{@user2.name}" }}}
        end

        assert_response :success
        assert_select "#notice", text: /mentioned too many users recently/
      end

      should "rate limit the creation of new forum topics" do
        Danbooru.config.stubs(:rate_limits_enabled?).returns(true)

        assert_difference(["ForumPost.count", "ForumTopic.count"], 1) do
          post_auth forum_topics_path, @user, params: { forum_topic: { title: "test", original_post_attributes: { body: "test" }}}
          assert_redirected_to forum_topic_path(ForumTopic.last)
        end

        assert_no_difference(["ForumPost.count", "ForumTopic.count"]) do
          post_auth forum_topics_path, @user, params: { forum_topic: { title: "test", original_post_attributes: { body: "test" }}}
          assert_response 429
        end
      end

      should "not allow regular users to create a topic in the Contests category" do
        assert_no_difference(["ForumPost.count", "ForumTopic.count"]) do
          post_auth forum_topics_path, @user, params: { forum_topic: { title: "raffle", category: "Contests", original_post_attributes: { body: "enter here" }}}
          assert_response 403
        end

        assert_no_difference(["ForumPost.count", "ForumTopic.count"]) do
          post_auth forum_topics_path, @user, params: { forum_topic: { title: "raffle", category: "contests", original_post_attributes: { body: "enter here" }}}
          assert_response 403
        end

        assert_no_difference(["ForumPost.count", "ForumTopic.count"]) do
          post_auth forum_topics_path, @user, params: { forum_topic: { title: "raffle", category_id: 4, original_post_attributes: { body: "enter here" }}}, as: :json
          assert_response 403
        end
      end

      should "allow moderators to create a topic in the Contests category" do
        assert_difference(["ForumPost.count", "ForumTopic.count"], 1) do
          post_auth forum_topics_path, @mod, params: { forum_topic: { title: "raffle", category: "Contests", original_post_attributes: { body: "enter here" }}}
        end

        forum_topic = ForumTopic.last
        assert_redirected_to(forum_topic_path(forum_topic))
        assert_equal("Contests", forum_topic.category)
      end

      should "not allow banned users to create topics" do
        assert_no_difference(["ForumPost.count", "ForumTopic.count"]) do
          post_auth forum_topics_path, create(:banned_user), params: { forum_topic: { title: "bababa", original_post_attributes: { body: "xaxaxa" }}}
          assert_response 403
        end
      end

      should "rate limit new topics by experience" do
        post_auth forum_topics_path, @user, params: { forum_topic: { title: "test", original_post_attributes: { body: "test" }}}
        assert_rate_limit("forum_topics:create", per_minute: 1.0 / 3, burst: 1)

        travel(25.hours)
        post_auth forum_topics_path, @user, params: { forum_topic: { title: "test", original_post_attributes: { body: "test" }}}
        assert_rate_limit("forum_topics:create", per_minute: 1, burst: 2)
      end

      should "rate limit invalid topics separately" do
        post_auth forum_topics_path, @user, params: { forum_topic: { title: "", original_post_attributes: { body: "test" }}}
        assert_rate_limit("forum_topics:create:invalid", per_minute: 60, burst: 5)
      end

      should "return 422 in the API when the minimum level is unknown" do
        post_auth forum_topics_path(format: :json), create(:moderator_user), params: { forum_topic: { title: "a", category: "General", min_level: "abc", original_post_attributes: { body: "b" }}}
        assert_response 422
        assert_equal(["is not included in the list"], response.parsed_body.dig("errors", "min_level"))
      end
    end

    context "update action" do
      should "return 422 for an invalid min_level" do
        put_auth forum_topic_path(@forum_topic), @mod, params: { forum_topic: { min_level: "foo" }}, as: :json

        assert_response 422
        assert_equal("None", @forum_topic.reload.min_level)
      end

      should "return 400 for an original post param that isn't a hash" do
        put_auth forum_topic_path(@forum_topic), @mod, params: { forum_topic: { original_post_attributes: ["x"] }}
        assert_response 400

        put_auth forum_topic_path(@forum_topic), @mod, params: { forum_topic: { original_post_attributes: [{ body: "x" }] }}, as: :json
        assert_response 400

        put_auth forum_topic_path(@forum_topic), @mod, params: { forum_topic: { original_post_attributes: { "0" => { body: "x" }}}}
        assert_response 400

        post_auth forum_topics_path, @mod, params: { forum_topic: { title: "x", original_post_attributes: { "0" => { body: "x" }}}}
        assert_response 400
      end

      should "not log an edit of the original post for an empty original post" do
        assert_no_difference("ModAction.count") do
          put_auth forum_topic_path(@forum_topic), @mod, params: { forum_topic: { original_post_attributes: {}}}, as: :json
        end

        assert_response 204
      end

      should "not update the original post if the ID of another post is given" do
        original_post = @forum_topic.original_post
        reply = create(:forum_post, topic: @forum_topic)

        put_auth forum_topic_path(@forum_topic), @mod, params: { forum_topic: { original_post_attributes: { id: reply.id, body: "new body" }}}, as: :json

        assert_response 404
        assert_not_equal("new body", original_post.reload.body)
        assert_not_equal("new body", reply.reload.body)
      end

      should "update the original post if its ID isn't given" do
        original_post = @forum_topic.original_post

        put_auth forum_topic_path(@forum_topic), @mod, params: { forum_topic: { original_post_attributes: { body: "new body" }}}, as: :json

        assert_response 204
        assert_equal("new body", original_post.reload.body)
        assert_equal(@mod, original_post.updater)
        assert_equal(original_post, ForumTopic.find(@forum_topic.id).original_post)
      end

      should "credit edits of the original post to the user who made them" do
        other_mod = create(:moderator_user)
        put_auth forum_topic_path(@forum_topic), other_mod, params: { forum_topic: { original_post_attributes: { body: "first edit" }}}
        put_auth forum_topic_path(@forum_topic), @mod, params: { forum_topic: { original_post_attributes: { body: "second edit" }}}

        mod_actions = ModAction.where(category: "forum_post_update", subject: @forum_topic.original_post).order(:id)
        assert_equal([other_mod.id, @mod.id], mod_actions.pluck(:creator_id))
      end

      should "allow mods to lock forum topics" do
        put_auth forum_topic_path(@forum_topic), @mod, params: { forum_topic: { is_locked: true }}

        assert_redirected_to forum_topic_path(@forum_topic)
        assert_equal(true, @forum_topic.reload.is_locked)
        assert_equal(@mod, @forum_topic.updater)
        assert_equal(@mod, @forum_topic.original_post.updater)
        assert(ModAction.exists?(category: "forum_topic_lock", subject: @forum_topic, creator: @mod))
      end

      should "not allow users to sticky their own topics" do
        put_auth forum_topic_path(@forum_topic), @user, params: { forum_topic: { is_sticky: true }}

        assert_response 403
        assert_equal(false, @forum_topic.reload.is_sticky?)
      end

      should "apply the line limits when a mod edits the original post of a topic created by the system user" do
        topic = create(:forum_topic, creator: User.system, original_post: build(:forum_post, creator: User.system, body: "abc"))
        put_auth forum_topic_path(topic), @mod, params: { forum_topic: { original_post_attributes: { id: topic.original_post.id, body: "a\n" * 1001 }}}

        assert_response :success
        assert_select "#notice", text: /can't be more than 1000 lines long/
        assert_equal("abc", topic.original_post.reload.body)
      end

      should "not update the original post when the user's mention limit is exhausted" do
        Danbooru.config.stubs(:rate_limits_enabled?).returns(true)
        @user2 = create(:user)
        RateLimit.create!(action: "mentions", key: @user.cache_key, points: 0, limited: false)

        assert_no_difference("Dmail.count") do
          put_auth forum_topic_path(@forum_topic), @user, params: { forum_topic: { title: "new title", original_post_attributes: { id: @forum_topic.original_post.id, body: "hi @#{@user2.name}" }}}
        end

        assert_response :success
        assert_select "#notice", text: /mentioned too many users recently/
        assert_equal("my forum topic", @forum_topic.reload.title)
        assert_equal("xxx", @forum_topic.original_post.body)
      end

      should "not allow mods to add mentions to another user's original post" do
        @user2 = create(:user)

        assert_no_difference("Dmail.count") do
          put_auth forum_topic_path(@forum_topic), @mod, params: { forum_topic: { original_post_attributes: { id: @forum_topic.original_post.id, body: "hi @#{@user2.name}" }}}
        end

        assert_response :success
        assert_select "#notice", text: /can't mention users in someone else's message/
        assert_equal("xxx", @forum_topic.original_post.reload.body)
      end

      should "allow users to update their own topics" do
        put_auth forum_topic_path(@forum_topic), @user, params: { forum_topic: { title: "test" }}

        assert_redirected_to forum_topic_path(@forum_topic)
        assert_equal("test", @forum_topic.reload.title)
        assert_equal(@user, @forum_topic.updater)
        assert_equal(@user, @forum_topic.original_post.updater)
      end

      should "not allow users to update locked topics" do
        @forum_topic.update!(is_locked: true, updater: create(:moderator_user))
        put_auth forum_topic_path(@forum_topic), @user, params: { forum_topic: { title: "test" }}

        assert_response 403
        assert_not_equal("test", @forum_topic.reload.title)
      end

      should "allow mods to update locked topics" do
        @forum_topic.update!(is_locked: true, updater: create(:moderator_user))
        put_auth forum_topic_path(@forum_topic), @mod, params: { forum_topic: { title: "test" }}

        assert_redirected_to forum_topic_path(@forum_topic)
        assert_equal("test", @forum_topic.reload.title)
        assert_equal(@mod, @forum_topic.updater)
        assert_equal(@mod, @forum_topic.original_post.updater)
      end

      should "not allow users to update deleted topics" do
        @forum_topic.soft_delete!(updater: @mod)
        put_auth forum_topic_path(@forum_topic), @user, params: { forum_topic: { title: "test", original_post_attributes: { id: @forum_topic.original_post.id, body: "test" }}}

        assert_response 403
        assert_equal("my forum topic", @forum_topic.reload.title)
        assert_equal("xxx", @forum_topic.original_post.body)
      end

      should "allow mods to update deleted topics" do
        @forum_topic.soft_delete!(updater: @mod)
        put_auth forum_topic_path(@forum_topic), @mod, params: { forum_topic: { title: "test" }}

        assert_redirected_to forum_topic_path(@forum_topic)
        assert_equal("test", @forum_topic.reload.title)
      end

      should "allow users to update the OP" do
        put_auth forum_topic_path(@forum_topic), @user, params: { forum_topic: { original_post_attributes: { body: "test", id: @forum_topic.original_post.id }}}

        assert_redirected_to forum_topic_path(@forum_topic)
        assert_equal("test", @forum_topic.original_post.reload.body)
        assert_equal(@user, @forum_topic.updater)
        assert_equal(@user, @forum_topic.original_post.updater)
      end

      should "not allow regular users to move a topic to the Contests category" do
        put_auth forum_topic_path(@forum_topic), @user, params: { forum_topic: { category: "Contests" }}

        assert_response 403
        assert_equal("General", @forum_topic.reload.category)

        put_auth forum_topic_path(@forum_topic), @user, params: { forum_topic: { category_id: 4 }}, as: :json

        assert_response 403
        assert_equal("General", @forum_topic.reload.category)
      end

      should "allow moderators to move a topic to the Contests category" do
        put_auth forum_topic_path(@forum_topic), @mod, params: { forum_topic: { category: "Contests" }}

        assert_redirected_to forum_topic_path(@forum_topic)
        assert_equal("Contests", @forum_topic.reload.category)
      end

      should "allow the creator to edit their topic if a moderator moved it to the Contests category, but not change its category" do
        @forum_topic.update!(category: "Contests", updater: @mod)

        get_auth edit_forum_topic_path(@forum_topic), @user
        assert_response :success
        assert_select "select[name='forum_topic[category]'] option", count: 1
        assert_select "select[name='forum_topic[category]'] option[value='Contests']", count: 1

        put_auth forum_topic_path(@forum_topic), @user, params: { forum_topic: { title: "updated raffle", category: "Contests" }}
        assert_redirected_to forum_topic_path(@forum_topic)
        assert_equal("updated raffle", @forum_topic.reload.title)
        assert_equal("Contests", @forum_topic.category)

        put_auth forum_topic_path(@forum_topic), @user, params: { forum_topic: { category: "General" }}
        assert_response 403
        assert_equal("Contests", @forum_topic.reload.category)
      end

      should "not change the title when the original post is changed to a blank body" do
        user = create(:user)
        topic = create(:forum_topic, creator: user, title: "old title", original_post: build(:forum_post, creator: user, body: "old body"))
        put_auth forum_topic_path(topic), user, params: { forum_topic: { title: "new title", original_post_attributes: { body: "" }}}, as: :json

        assert_response 422
        assert_equal("old title", topic.reload.title)
        assert_equal("old body", topic.original_post.reload.body)
      end

      should "not let moderators raise a topic's level above their own" do
        put_auth forum_topic_path(@forum_topic), @mod, params: { forum_topic: { min_level: "Admin" }}
        assert_equal("None", @forum_topic.reload.min_level)

        put_auth forum_topic_path(@forum_topic), @mod, params: { forum_topic: { min_level: "Moderator" }}
        assert_equal("Moderator", @forum_topic.reload.min_level)
      end

      should "return 422 for a blank min_level" do
        mod = create(:moderator_user)
        topic = create(:forum_topic, creator: mod)

        put_auth forum_topic_path(topic), mod, params: { forum_topic: { min_level: "" }}, as: :json

        assert_response 422
        assert_equal("None", topic.reload.min_level)
      end

      should "not allow removing the BUR from the first post when editing the topic" do
        user = create(:user, created_at: 1.month.ago)
        bur = as(user) { create(:bulk_update_request, user: user) }
        forum_post = bur.forum_post
        assert_equal(true, forum_post.is_original_post?)

        put_auth forum_topic_path(forum_post.topic), user, params: { forum_topic: { original_post_attributes: { id: forum_post.id, body: "nothing here" }}}

        assert_response :success
        assert_select "body", text: /must contain \[bur:#{bur.id}\]/
        assert_match(/\[bur:#{bur.id}\]/, forum_post.reload.body)

        put_auth forum_topic_path(forum_post.topic), user, params: { forum_topic: { original_post_attributes: { id: forum_post.id, body: "[bur:#{bur.id}]\n\nnew reason" }}}
        assert_match(/new reason/, forum_post.reload.body)
      end

      context "with malformed values" do
        setup do
          @moderator = create(:moderator_user)
          @topic = create(:mod_up_forum_topic, category: "Tags")
          @original_post = create(:forum_post, topic: @topic, creator: @topic.creator, body: "old body")
        end

        should "not change the original post when its ID is malformed" do
          put_auth forum_topic_path(@topic, format: :json), @moderator, params: { forum_topic: { original_post_attributes: { id: "#{@original_post.id}abc", body: "new body" }}}

          assert_response 404
          assert_equal("old body", @original_post.reload.body)
        end

        should "not change the minimum level or category when they're false" do
          put_auth forum_topic_path(@topic, format: :json), @moderator, params: { forum_topic: { min_level: false }}, as: :json
          assert_response 422
          assert_equal("Moderator", @topic.reload.min_level)

          put_auth forum_topic_path(@topic, format: :json), @moderator, params: { forum_topic: { category_id: false }}, as: :json
          assert_response 422
          assert_equal("Tags", @topic.reload.category)
        end

        should "not change the minimum level when it has extra characters after the number" do
          put_auth forum_topic_path(@topic, format: :json), @moderator, params: { forum_topic: { min_level: "0abc" }}

          assert_response 422
          assert_equal(["is not included in the list"], response.parsed_body.dig("errors", "min_level"))
          assert_equal("Moderator", @topic.reload.min_level)
        end
      end
    end

    context "destroy action" do
      should "mark the topic and all posts as deleted" do
        @post = create(:forum_post, topic: @forum_topic, creator: @user)
        delete_auth forum_topic_path(@forum_topic), @mod

        assert_redirected_to(@forum_topic)
        assert_equal(true, @forum_topic.reload.is_deleted?)
        assert_equal(@mod, @forum_topic.updater)
        assert_equal(true, @forum_topic.forum_posts.all?(&:is_deleted?))
        assert_equal(true, @forum_topic.forum_posts.all? { |post| post.updater == @mod })
        assert(ModAction.exists?(category: "forum_topic_delete", subject: @forum_topic, creator: @mod))
      end

      should "not allow deleting a topic that is already deleted" do
        @forum_topic.update!(is_deleted: true, updater: create(:moderator_user))
        delete_auth forum_topic_path(@forum_topic), @mod

        assert_response 403
        assert_equal(false, ModAction.exists?(category: "forum_topic_delete", subject: @forum_topic, creator: @mod))
      end

      should "not allow users to delete their own topics" do
        delete_auth forum_topic_path(@forum_topic), @user

        assert_response 403
        assert_equal(false, @forum_topic.reload.is_deleted?)
      end
    end

    context "undelete action" do
      should "mark the topic and all posts as undeleted" do
        @forum_topic.update!(is_deleted: true, updater: create(:moderator_user))
        post_auth undelete_forum_topic_path(@forum_topic), @mod

        assert_redirected_to(@forum_topic)
        assert_equal(false, @forum_topic.reload.is_deleted?)
        assert_equal(@mod, @forum_topic.updater)
        assert_equal(false, @forum_topic.forum_posts.all?(&:is_deleted?))
        assert_equal(true, @forum_topic.forum_posts.all? { |post| post.updater == @mod })
        assert(ModAction.exists?(category: "forum_topic_undelete", subject: @forum_topic, creator: @mod))
      end

      should_when_fixed "not undelete posts that were deleted before the topic was (#7210)" do
        deleted_post = as(@user) { create(:forum_post, topic: @forum_topic) }
        delete_auth forum_post_path(deleted_post), @mod
        delete_auth forum_topic_path(@forum_topic), @mod
        post_auth undelete_forum_topic_path(@forum_topic), @mod

        assert_equal(true, deleted_post.reload.is_deleted?)
      end

      should "not allow undeleting a topic that is not deleted" do
        post_auth undelete_forum_topic_path(@forum_topic), @mod

        assert_response 403
        assert_equal(false, ModAction.exists?(category: "forum_topic_undelete", subject: @forum_topic, creator: @mod))
      end

      should "not allow users to undelete their own topics" do
        @forum_topic.update!(is_deleted: true, updater: create(:moderator_user))
        post_auth undelete_forum_topic_path(@forum_topic), @user

        assert_response 403
        assert_equal(true, @forum_topic.reload.is_deleted?)
      end
    end
  end
end
