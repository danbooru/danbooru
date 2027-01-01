require "test_helper"

class ForumPostsControllerTest < ActionDispatch::IntegrationTest
  context "The forum posts controller" do
    setup do
      @user = create(:user)
      @other_user = create(:user)
      @mod = create(:moderator_user)
      @forum_topic = as(@user) { create(:forum_topic, title: "my forum topic", creator: @user) }
      @forum_post = create(:forum_post, creator: @user, topic: @forum_topic, body: "alias xxx -> yyy")
    end

    context "with votes" do
      setup do
        as(@user) do
          @bulk_update_request = create(:bulk_update_request, forum_post: @forum_post)
          @vote = create(:forum_post_vote, forum_post: @forum_post, score: 1)
          @forum_post.reload
        end
      end

      should "render the vote links and existing votes on the topic page" do
        get_auth forum_topic_path(@forum_topic), @mod
        assert_response :success
        assert_select "a[title='Vote up']"
        assert_select ".vote-score-up"
      end
    end

    context "index action" do
      setup do
        @admin = create(:admin_user)
        @linked_forum = as(@user) { create(:forum_post, body: "[[yyy]]", topic: build(:forum_topic, title: "my topic", category_id: 1)) }
        @mod_forum = as(@mod) { create(:forum_post, creator: @mod, topic: build(:forum_topic, min_level: User::Levels::MODERATOR)) }
        @admin_forum = as(@admin) { create(:forum_post, creator: @admin, topic: build(:forum_topic, min_level: User::Levels::ADMIN)) }
        @unrelated_forum = as(@user) { create(:forum_post, is_deleted: true) }
        create(:forum_post_vote, forum_post: @forum_post)

        @bur_forum = as(@user) { create(:forum_post, topic: build(:forum_topic, title: "bur")) }
        create(:bulk_update_request, forum_post: @bur_forum, script: "alias xxx -> yyy")
      end

      should "search for posts linked to any of a list of wiki pages" do
        zzz_forum = as(@user) { create(:forum_post, body: "[[zzz]]") }

        get forum_posts_path, params: { search: { linked_to: ["Yyy", "zzz"] }}, as: :json
        assert_response :success
        assert_equal([zzz_forum.id, @bur_forum.id, @linked_forum.id].sort, response.parsed_body.pluck("id").sort)
      end

      should "find links at the end of long forum posts" do
        forum_post = create(:forum_post, body: "#{"line\n" * 900}[[touhou]]")

        get forum_posts_path(search: { linked_to: "touhou" }, format: :json)
        assert_equal([forum_post.id], response.parsed_body.pluck("id"))
      end

      should "return 422 for a linked_to param that isn't a string or a list of strings" do
        get forum_posts_path, params: { search: { linked_to: [{ a: "yyy" }] }}, as: :json
        assert_response 422
        assert_equal("linked_to must be a list of strings", response.parsed_body["message"])

        get forum_posts_path, params: { search: { linked_to: { a: "yyy" }}}, as: :json
        assert_response 422
      end

      should "search for posts that reply to a forum post or to its topic" do
        target = as(@user) { create(:forum_post, body: "See forum #1") }
        as(@user) { target.update!(body: "See forum ##{target.id} and topic ##{target.topic_id}") }
        post_reply = as(@user) { create(:forum_post, body: "See forum ##{target.id}") }
        topic_reply = as(@user) { create(:forum_post, body: "See topic ##{target.topic_id}") }
        as(@user) { create(:forum_post, body: "See forum ##{target.id}", is_deleted: true) }
        later_reply = as(@user) { create(:forum_post, topic: target.topic, body: "See forum ##{target.id}") }

        get forum_posts_path, params: { search: { linked_to_forum_post: target.id }}, as: :json
        assert_response :success
        assert_equal([later_reply.id, topic_reply.id, post_reply.id], response.parsed_body.pluck("id"))

        get forum_posts_path, params: { search: { linked_to_forum_post: later_reply.id }}, as: :json
        assert_equal([], response.parsed_body.pluck("id"))
      end

      should "not show replies to forum posts the user can't see" do
        reply = as(@user) { create(:forum_post, body: "See forum ##{@mod_forum.id}") }

        get_auth forum_posts_path, @user, params: { search: { linked_to_forum_post: @mod_forum.id }}, as: :json
        assert_equal([], response.parsed_body.pluck("id"))

        get_auth forum_posts_path, @mod, params: { search: { linked_to_forum_post: @mod_forum.id }}, as: :json
        assert_equal([reply.id], response.parsed_body.pluck("id"))
      end

      should "return 422 for a linked_to_forum_post param that isn't an integer" do
        get forum_posts_path, params: { search: { linked_to_forum_post: "abc" }}, as: :json
        assert_response 422
        assert_equal("linked_to_forum_post must be an integer", response.parsed_body["message"])

        get forum_posts_path, params: { search: { linked_to_forum_post: [1] }}, as: :json
        assert_response 422
      end

      should "find posts by topic title when the search form's category is left blank" do
        forum_post = create(:forum_post, topic: create(:forum_topic, title: "foo thing"))

        get forum_posts_path(search: { topic: { title_matches: "foo", category: "" }, body_matches: "", creator_name: "", linked_to: "" })
        assert_response :redirect
        follow_redirect!

        assert_response :success
        assert_select "[id^=forum-post-]", count: 1
        assert_select "#forum-post-#{forum_post.id}", count: 1
      end

      context "as a user" do
        should "render" do
          get_auth forum_posts_path, @user

          assert_response :success
          assert_select ".forum-post-topic-title a", text: @forum_topic.title
          assert_select ".forum-post-excerpt a[href='#{forum_post_path(@forum_post)}']", text: @forum_post.body
        end

        forum_posts = respond_to_search.as_user { @user }

        should forum_posts.search_params.with { [@bur_forum, @linked_forum, @forum_post] }
        should forum_posts.search_params(body_matches: "xxx").with { @forum_post }
        should forum_posts.search_params(body_matches: "bababa").with { [] }
        should forum_posts.search_params(is_deleted: "true").with { [] }
        should forum_posts.search_params(linked_to: "yyy").with { [@bur_forum, @linked_forum] }
        should forum_posts.search_params(linked_to: "Yyy").with { [@bur_forum, @linked_forum] }

        should forum_posts.search_params(topic: { title_matches: "my forum topic" }).with { @forum_post }
        should forum_posts.search_params(topic: { category_id: 1 }).with { @linked_forum }
        should forum_posts.search_params(has_bulk_update_request: "true").with { @bur_forum }
        should forum_posts.search_params(has_votes: "true").with { @forum_post }
        should forum_posts.search_params(has_dtext_links: "true").with { @linked_forum }
        should forum_posts.search_params(creator_id: -> { @user.id }).with { @forum_post }
        should forum_posts.search_params(creator: { name: -> { @mod.name }}).with { [] }
      end

      context "as a moderator" do
        should respond_to_search.as_user { @mod }.with { [@bur_forum, @unrelated_forum, @mod_forum, @linked_forum, @forum_post] }
        should respond_to_search.as_user { @mod }.search_params(creator: { name: -> { @mod.name }}).with { @mod_forum }
      end

      context "as an admin" do
        should respond_to_search.as_user { @admin }.with { [@bur_forum, @unrelated_forum, @admin_forum, @mod_forum, @linked_forum, @forum_post] }
      end
    end

    context "search action" do
      should "render" do
        get search_forum_posts_path

        assert_response :success
        assert_select "form[action='#{forum_posts_path}'] input[name='search[topic][title_matches]']"
        assert_select "form input[name='search[body_matches]']"
      end
    end

    context "show action" do
      should "raise an error if the user doesn't have permission to view the topic" do
        as(@user) { @forum_post.topic.update(min_level: User::Levels::ADMIN) }
        get_auth forum_post_path(@forum_post), @user

        assert_response 403
      end

      should "redirect to the forum topic" do
        get forum_post_path(@forum_post)
        assert_redirected_to forum_topic_path(@forum_post.topic, anchor: "forum_post_#{@forum_post.id}")
      end

      should "redirect to the page of the topic that the forum post is on" do
        Danbooru.config.stubs(:posts_per_page).returns(2)
        posts = Array.new(2) { |n| create(:forum_post, topic: @forum_topic, creator: @user, created_at: (n + 1).minutes.from_now) }

        get forum_post_path(posts.first)
        assert_redirected_to forum_topic_path(@forum_topic, anchor: "forum_post_#{posts.first.id}")

        get forum_post_path(posts.last)
        assert_redirected_to forum_topic_path(@forum_topic, page: 2, anchor: "forum_post_#{posts.last.id}")
      end

      should "not allow viewing deleted posts" do
        deleted_forum_post = create(:forum_post, is_deleted: true)
        get_auth forum_post_path(deleted_forum_post), @user

        assert_response 403
      end

      should "escape the ID and page when redirecting from old Danbooru 1 URLs" do
        get "/forum/show/1", params: { page: "2" }
        assert_redirected_to "/forum_posts/1?page=2"

        get "/forum/show/%C3%A9", params: { page: "é&a=b" }
        assert_redirected_to "/forum_posts/%C3%A9?page=%C3%A9%26a%3Db"
      end
    end

    context "edit action" do
      should "render if the editor is the creator of the topic" do
        get_auth edit_forum_post_path(@forum_post), @user

        assert_response :success
        assert_select "textarea[name='forum_post[body]']", text: @forum_post.body
      end

      should "render if the editor is a moderator" do
        get_auth edit_forum_post_path(@forum_post), @mod

        assert_response :success
        assert_select "textarea[name='forum_post[body]']", text: @forum_post.body
      end

      should "fail if the editor is not the creator of the topic and is not a moderator" do
        get_auth edit_forum_post_path(@forum_post), @other_user
        assert_response(403)
      end

      should "fail if the topic is private and the editor is unauthorized" do
        as(@user) { @forum_post.topic.update(min_level: User::Levels::ADMIN) }
        get_auth edit_forum_post_path(@forum_post), @user
        assert_response(403)
      end
    end

    context "new action" do
      should "render" do
        get_auth new_forum_post_path, @user, params: { topic_id: @forum_topic.id }
        assert_response :success
        assert_select "input.button-primary[type=submit][value=Post]"
        assert_select "button[name=cancel]", false
      end

      should "return 400 for a missing topic" do
        get_auth new_forum_post_path, @user
        assert_response 400

        get_auth new_forum_post_path(format: :json), @user
        assert_response 400
      end

      should "return 404 for a nonexistent topic" do
        get_auth new_forum_post_path(format: :json), @user, params: { topic_id: 0 }
        assert_response 404
      end

      should "return 404 for a topic the user can't see" do
        hidden_topic = as(@mod) { create(:mod_up_forum_topic) }
        get_auth new_forum_post_path(format: :json), @user, params: { topic_id: hidden_topic.id }

        assert_response 404
      end

      should "not allow unauthorized users to quote posts in private forum topics" do
        as(@user) { @forum_post.topic.update(min_level: User::Levels::ADMIN) }
        get_auth new_forum_post_path, @user, params: { post_id: @forum_post.id }

        assert_response 403
      end

      should "not allow unauthorized users to quote deleted posts" do
        @deleted_post = create(:forum_post, creator: @other_user, topic: @forum_topic, body: "deleted body", is_deleted: true)
        get_auth new_forum_post_path(format: :json), @user, params: { post_id: @deleted_post.id }

        assert_response 403
        assert_not_includes(response.body, "deleted body")
      end

      should "allow moderators to quote deleted posts" do
        @deleted_post = create(:forum_post, creator: @other_user, topic: @forum_topic, body: "deleted body", is_deleted: true)
        get_auth new_forum_post_path(format: :json), @mod, params: { post_id: @deleted_post.id }

        assert_response :success
        assert_includes(response.parsed_body["body"], "deleted body")
      end
    end

    context "create action" do
      should "return an error for a missing body" do
        assert_no_difference("ForumPost.count") do
          post_auth forum_posts_path, @user, params: { forum_post: { topic_id: @forum_topic.id }}, as: :json
        end

        assert_response 422
      end

      should "return an error for a missing topic" do
        assert_no_difference("ForumPost.count") do
          post_auth forum_posts_path, @user, params: { forum_post: { body: "xxx" }}, as: :json
        end

        assert_response 422
        assert_equal({ "errors" => { "topic" => ["must exist"] }}, response.parsed_body)
      end

      should "return an error for a nonexistent topic" do
        post_auth forum_posts_path, @user, params: { forum_post: { body: "xxx", topic_id: 0 }}, as: :json

        assert_response 422
        assert_equal({ "errors" => { "topic" => ["must exist"] }}, response.parsed_body)
      end

      should "return an error for a topic ID that isn't a whole number" do
        assert_no_difference("ForumPost.count") do
          post_auth forum_posts_path, @user, params: { forum_post: { body: "xxx", topic_id: "#{@forum_topic.id}abc" }}, as: :json
        end

        assert_response 422
        assert_equal({ "errors" => { "topic" => ["must exist"] }}, response.parsed_body)
      end

      should "show the form with an error for a missing topic in HTML" do
        post_auth forum_posts_path, @user, params: { forum_post: { body: "xxx" }}

        assert_response :success
        assert_select "textarea", text: "xxx"
      end

      should "show who last replied to the topic in the topic list" do
        post_auth forum_posts_path, @other_user, params: { forum_post: { body: "test", topic_id: @forum_topic.id }}
        get forum_topics_path
        assert_select "#forum-topic-#{@forum_topic.id} .updated-by-column a", text: @other_user.pretty_name

        delete_auth forum_post_path(ForumPost.last), @mod
        get forum_topics_path
        assert_select "#forum-topic-#{@forum_topic.id} .updated-by-column a", text: @user.pretty_name
      end

      should "create a new forum post" do
        assert_difference("ForumPost.count", 1) do
          post_auth forum_posts_path, @user, params: { forum_post: { body: "xaxaxa", topic_id: @forum_topic.id }}

          assert_redirected_to(forum_topic_path(@forum_topic))
          assert_equal(@user, @forum_topic.forum_posts.last.creator)
          assert_equal(@user, @forum_topic.forum_posts.last.updater)
        end
      end

      should "redirect to the last page of the topic" do
        Danbooru.config.stubs(:posts_per_page).returns(2)
        create(:forum_post, topic: @forum_topic, creator: @user)

        post_auth forum_posts_path, @user, params: { forum_post: { topic_id: @forum_topic.id, body: "xaxaxa" }}
        assert_redirected_to forum_topic_path(@forum_topic, page: 2)
      end

      should "not allow unauthorized users to create posts in private topics" do
        as(@user) { @forum_post.topic.update!(min_level: User::Levels::ADMIN) }

        assert_no_difference("ForumPost.count") do
          post_auth forum_posts_path, @user, params: { forum_post: { body: "xaxaxa", topic_id: @forum_topic.id }}, as: :json
        end

        # Return the same error as for a nonexistent topic, so the response doesn't reveal that the topic exists.
        assert_response 422
        assert_equal({ "errors" => { "topic" => ["must exist"] }}, response.parsed_body)
      end

      should "not allow non-moderators to create posts in locked topics" do
        as(@user) { @forum_post.topic.update!(is_locked: true) }

        post_auth forum_posts_path, @user, params: { forum_post: { body: "xaxaxa", topic_id: @forum_topic.id }}
        assert_response 403
      end

      should "allow moderators to create posts in locked topics" do
        as(@user) { @forum_post.topic.update!(is_locked: true) }

        assert_difference("@forum_topic.forum_posts.count", 1) do
          post_auth forum_posts_path, @mod, params: { forum_post: { body: "xaxaxa", topic_id: @forum_topic.id }}
        end

        assert_redirected_to(forum_topic_path(@forum_topic))
      end

      should "not save replies to deleted topics" do
        topic = travel_to(1.month.ago) { create(:forum_topic, creator: @user, original_post: build(:forum_post, creator: @user)) }
        delete_auth forum_topic_path(topic), @mod
        topic.reload
        assert_equal(true, topic.is_deleted?)

        post_auth forum_posts_path, @user, params: { forum_post: { topic_id: topic.id, body: "a reply" }}
        post_auth forum_posts_path, @mod, params: { forum_post: { topic_id: topic.id, body: "a reply" }}

        assert_equal(1, topic.forum_posts.count)
        assert_equal([topic.updated_at, topic.response_count], ForumTopic.find(topic.id).then { [it.updated_at, it.response_count] })
      end

      should "return an error for non-ASCII links that are under 2048 characters, but over 2048 bytes" do
        body = "https://example.com/#{("あ".."ん").to_a.join * 18}"
        assert_operator(body.length, :<, 2048)

        post_auth forum_posts_path(format: :json), @user, params: { forum_post: { topic_id: @forum_topic.id, body: body }}
        assert_response 422
      end

      should "not cause errors when a forum post embeds a bulk update request or links to a forum post with an ID too big for the database" do
        post_auth forum_posts_path, @user, params: { forum_post: { topic_id: @forum_topic.id, body: "[bur:99999999999999999999999] forum #99999999999999999999999" }}
        assert_equal(@user, @forum_topic.forum_posts.last.creator)

        get forum_topic_path(@forum_topic)
        assert_response :success
        assert_select ".forum-post .prose", text: /bulk update request #99999999999999999999999 does not exist\./
      end

      should "not allow banned users to create posts" do
        assert_no_difference("ForumPost.count") do
          post_auth forum_posts_path, create(:banned_user), params: { forum_post: { body: "xaxaxa", topic_id: @forum_topic.id }}
          assert_response 403
        end
      end

      should "rate limit new forum posts by level and experience" do
        post_auth forum_posts_path, create(:builder_user), params: { forum_post: { body: "xaxaxa", topic_id: @forum_topic.id }}
        assert_rate_limit("forum_posts:create", per_minute: 1, burst: 10)

        post_auth forum_posts_path, @user, params: { forum_post: { body: "xaxaxa", topic_id: @forum_topic.id }}
        assert_rate_limit("forum_posts:create", per_minute: 0.5, burst: 2)

        travel(25.hours)
        post_auth forum_posts_path, @user, params: { forum_post: { body: "xaxaxa", topic_id: @forum_topic.id }}
        assert_rate_limit("forum_posts:create", per_minute: 1, burst: 3)
      end

      should "rate limit invalid forum posts separately" do
        post_auth forum_posts_path, @user, params: { forum_post: { body: "", topic_id: @forum_topic.id }}
        assert_rate_limit("forum_posts:create:invalid", per_minute: 60, burst: 1)
      end

      should "redirect to the page with the new reply when it fills up a page or starts a new one" do
        Danbooru.config.stubs(:posts_per_page).returns(2)
        topic = create(:forum_topic, original_post: build(:forum_post))

        post_auth forum_posts_path, @user, params: { forum_post: { topic_id: topic.id, body: "second" }}
        assert_redirected_to forum_topic_path(topic)

        post_auth forum_posts_path, @user, params: { forum_post: { topic_id: topic.id, body: "third" }}
        assert_redirected_to forum_topic_path(topic, page: 2)
        follow_redirect!
        assert_select "#forum_post_#{ForumPost.last.id}", text: /third/
      end
    end

    context "update action" do
      should "allow users to update their own posts" do
        put_auth forum_post_path(@forum_post), @user, params: { forum_post: { body: "test" }}

        assert_redirected_to(forum_topic_path(@forum_topic, anchor: "forum_post_#{@forum_post.id}"))
        assert_equal("test", @forum_post.reload.body)
        assert_equal(@user, @forum_post.updater)
      end

      should "not allow users to update their own posts in locked topics" do
        as(@user) { @forum_post.topic.update!(is_locked: true) }

        put_auth forum_post_path(@forum_post), @user, params: { forum_post: { body: "test" }}
        assert_response 403
      end

      should "not allow users to update other people's posts" do
        put_auth forum_post_path(@forum_post), @other_user, params: { forum_post: { body: "test" }}

        assert_response 403
        assert_not_equal("test", @forum_post.reload.body)
        assert_equal(@forum_post.creator, @forum_post.updater)
      end

      should "allow moderators to update other people's posts" do
        put_auth forum_post_path(@forum_post), @mod, params: { forum_post: { body: "test" }}

        assert_redirected_to(forum_topic_path(@forum_topic, anchor: "forum_post_#{@forum_post.id}"))
        assert_equal(@mod, @forum_post.reload.updater)
        assert_match(/updated forum ##{@forum_post.id}/, ModAction.last.description)
        assert_equal(@forum_post, ModAction.last.subject)
        assert_equal(@mod, ModAction.last.creator)
      end
    end

    context "destroy action" do
      should "allow mods to delete posts" do
        @forum_reply = create(:forum_post, topic: @forum_topic, creator: @user, updater: @user)
        delete_auth forum_post_path(@forum_reply), @mod

        assert_redirected_to(@forum_reply)
        assert_equal(true, @forum_reply.reload.is_deleted?)
        assert_equal(@mod, @forum_reply.updater)
        assert_match(/deleted forum ##{@forum_reply.id}/, ModAction.last.description)
        assert_equal(@forum_reply, ModAction.last.subject)
        assert_equal(@mod, ModAction.last.creator)
        assert_equal("forum_post_delete", ModAction.last.category)
      end

      should "not allow users to delete their own posts" do
        @forum_reply = create(:forum_post, topic: @forum_topic, creator: @user)
        delete_auth forum_post_path(@forum_reply), @user

        assert_response 403
        assert_equal(false, @forum_reply.reload.is_deleted?)
        assert_equal(@forum_reply.creator, @forum_reply.updater)
      end

      should "not allow deleting the OP of an active topic" do
        delete_auth forum_post_path(@forum_topic.original_post), @mod

        assert_redirected_to(@forum_topic.original_post)
        assert_equal(false, @forum_topic.original_post.reload.is_deleted?)
        assert_equal(@forum_topic.original_post.creator, @forum_topic.original_post.updater)
      end

      should "mark all pending moderation reports against the post as handled" do
        forum_reply = create(:forum_post, topic: @forum_topic, creator: @user)
        report1 = create(:moderation_report, model: forum_reply, status: :pending)
        report2 = create(:moderation_report, model: forum_reply, status: :rejected, updater: @user)

        delete_auth forum_post_path(forum_reply), @mod

        assert_redirected_to(forum_post_path(forum_reply))
        assert_equal(true, forum_reply.reload.is_deleted?)
        assert_equal(true, report1.reload.handled?)
        assert_equal(true, report2.reload.rejected?)
        assert_equal(1, ModAction.moderation_report_handled.where(creator: @mod).count)
      end
    end

    context "undelete action" do
      should "allow mods to undelete posts" do
        @forum_reply = create(:forum_post, topic: @forum_topic, creator: @user, is_deleted: true)
        post_auth undelete_forum_post_path(@forum_reply), @mod

        assert_redirected_to(@forum_reply)
        assert_equal(false, @forum_reply.reload.is_deleted?)
        assert_equal(@mod, @forum_reply.updater)
        assert_match(/updated forum ##{@forum_reply.id}/, ModAction.last.description)
        assert_equal(@forum_reply, ModAction.last.subject)
        assert_equal(@mod, ModAction.last.creator)
        assert_equal("forum_post_update", ModAction.last.category)
      end

      should "not allow users to undelete their own posts" do
        @forum_reply = create(:forum_post, topic: @forum_topic, creator: @user, is_deleted: true)
        post_auth undelete_forum_post_path(@forum_reply), @user

        assert_response 403
        assert_equal(true, @forum_reply.reload.is_deleted?)
        assert_equal(@forum_reply.creator, @forum_reply.updater)
      end

      should "not allow undeleting posts in deleted topics" do
        @forum_reply = create(:forum_post, topic: @forum_topic, creator: @user)
        as(@user) { @forum_topic.update!(is_deleted: true) }
        assert_equal(true, @forum_reply.reload.is_deleted?)

        post_auth undelete_forum_post_path(@forum_reply), @mod

        assert_response 403
        assert_equal(true, @forum_reply.reload.is_deleted?)
        assert_equal(@forum_reply.creator, @forum_reply.updater)
      end
    end
  end
end
