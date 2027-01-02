require "test_helper"

class ForumPostComponentTest < ViewComponent::TestCase
  def render_forum_post(forum_post, current_user: User.anonymous, **options)
    as(current_user) do
      render_inline(ForumPostComponent.new(forum_post: forum_post, current_user: current_user, **options))
    end
  end

  context "The ForumPostComponent" do
    setup do
      @forum_post = as(create(:user)) { create(:forum_post) }
    end

    context "for a regular forum post" do
      should "render for Anonymous" do
        render_forum_post(@forum_post, current_user: User.anonymous)

        assert_css("article#forum_post_#{@forum_post.id}")
      end

      should "render for a Member" do
        render_forum_post(@forum_post, current_user: create(:user))

        assert_css("article#forum_post_#{@forum_post.id}")
      end
    end

    context "for the original post of a topic" do
      setup do
        @original_post = @forum_post.topic.original_post
      end

      should "show the topic actions to moderators" do
        render_forum_post(@original_post, original_forum_post_id: @original_post.id, current_user: create(:moderator_user))

        assert_css("a", text: "Delete")
        assert_css("a", text: "Lock")
        assert_css("a", text: "Sticky")
      end

      should "not show the topic actions to the topic creator" do
        render_forum_post(@original_post, original_forum_post_id: @original_post.id, current_user: @original_post.creator)

        assert_css("a", text: "Edit")
        assert_no_css("a", text: "Delete")
        assert_no_css("a", text: "Lock")
        assert_no_css("a", text: "Sticky")
      end

      should "not show the topic actions on replies" do
        @reply = as(create(:user)) { create(:forum_post, topic: @forum_post.topic) }
        render_forum_post(@reply, original_forum_post_id: @original_post.id, current_user: create(:moderator_user))

        assert_no_css("a[href='/forum_topics/#{@forum_post.topic_id}'][data-method='delete']")
        assert_no_css("a", text: "Lock")
        assert_no_css("a", text: "Sticky")
      end
    end

    context "for a locked and sticky topic" do
      setup do
        @original_post = @forum_post.topic.original_post
        @forum_post.topic.update!(is_locked: true, is_sticky: true)
      end

      should "let moderators unlock and unsticky the topic" do
        render_forum_post(@original_post, original_forum_post_id: @original_post.id, current_user: create(:moderator_user))

        assert_css("a[data-method='put'][href*='is_locked%5D=false']", text: "Unlock")
        assert_css("a[data-method='put'][href*='is_sticky%5D=false']", text: "Unsticky")
      end

      should "only let moderators reply" do
        render_forum_post(@forum_post, current_user: create(:moderator_user))
        assert_css("a", exact_text: "Reply")

        render_forum_post(@forum_post, current_user: create(:user))
        assert_no_css("a", exact_text: "Reply")
      end
    end

    context "for a deleted topic" do
      should "let moderators undelete the topic" do
        @original_post = @forum_post.topic.original_post
        as(create(:moderator_user)) { @forum_post.topic.soft_delete! }
        render_forum_post(@original_post.reload, original_forum_post_id: @original_post.id, current_user: create(:moderator_user))

        assert_css("a[data-method='post'][href='/forum_topics/#{@forum_post.topic_id}/undelete']", text: "Undelete")
        assert_no_css("a[href='/forum_topics/#{@forum_post.topic_id}'][data-method='delete']")
      end
    end

    context "for a deleted reply" do
      setup do
        @reply = as(create(:user)) { create(:forum_post, topic: @forum_post.topic) }
        as(create(:moderator_user)) { @reply.delete! }
      end

      should "let moderators undelete the reply" do
        render_forum_post(@reply, original_forum_post_id: @forum_post.id, current_user: create(:moderator_user))

        assert_text("(deleted)")
        assert_css("a[data-method='post'][href='/forum_posts/#{@reply.id}/undelete']", text: "Undelete")
        assert_no_css("a[href='/forum_posts/#{@reply.id}'][data-method='delete']")
      end

      should "not be shown to members" do
        render_forum_post(@reply, original_forum_post_id: @forum_post.id, current_user: create(:user))

        assert_no_css("article")
      end
    end

    context "for a bulk update request" do
      setup do
        @bur = create(:bulk_update_request)
      end

      should "let the requester edit and reject the request" do
        render_forum_post(@bur.forum_post, current_user: @bur.user)

        assert_css("a[href='/bulk_update_requests/#{@bur.id}/edit']", text: "Edit BUR")
        assert_css("a[href='/bulk_update_requests/#{@bur.id}'][data-method='delete']", text: "Reject BUR")
        assert_no_css("a", text: "Approve BUR")
      end

      should "let admins approve the request" do
        render_forum_post(@bur.forum_post, current_user: create(:admin_user))

        assert_css("a[href='/bulk_update_requests/#{@bur.id}/approve'][data-method='post']", text: "Approve BUR")
      end

      should "not let other members edit, approve, or reject the request" do
        render_forum_post(@bur.forum_post, current_user: create(:user))

        assert_no_css("a", text: "Edit BUR")
        assert_no_css("a", text: "Approve BUR")
        assert_no_css("a", text: "Reject BUR")
      end
    end

    context "for a forum post deleted by a moderator" do
      setup do
        @forum_post = as(create(:user)) { create(:forum_post) }
        as(create(:mod_user)) { @forum_post.topic.soft_delete! }
      end

      should "show the moderator's name to another moderator" do
        render_forum_post(@forum_post, current_user: create(:moderator_user))

        assert_css("article .edit-notice .user", text: @forum_post.updater.pretty_name)
      end

      should "not show the moderator's name to a member" do
        render_forum_post(@forum_post, current_user: create(:user))

        assert_no_css("article .edit-notice .user")
      end
    end

    context "for a forum post edited by a moderator" do
      setup do
        @moderator = create(:moderator_user)
        as(@moderator) { @forum_post.update!(body: "edited", updater: @moderator) }
      end

      should "show the moderator's name to other moderators" do
        render_forum_post(@forum_post, current_user: create(:moderator_user))

        assert_css("article .edit-notice .user", text: @moderator.pretty_name)
      end

      should "say it was updated by a moderator to members" do
        render_forum_post(@forum_post, current_user: create(:user))

        assert_css("article .edit-notice", text: /Updated\s+by a moderator/)
        assert_no_css("article .edit-notice .user")
      end
    end

    context "for a forum post by a banned user" do
      should "only show the ban link to moderators once the ban has expired" do
        create(:ban, user: @forum_post.creator, duration: 1.day)

        render_forum_post(@forum_post, current_user: create(:moderator_user))
        assert_no_css("a", text: "Ban User")

        travel_to(2.days.from_now) do
          @forum_post.creator.reload
          render_forum_post(@forum_post, current_user: create(:moderator_user))
          assert_css("a", text: "Ban User")
        end
      end
    end

    context "for a forum post with moderation reports" do
      should "show the report notice to moderators" do
        create(:moderation_report, model: @forum_post)
        render_forum_post(@forum_post, current_user: create(:moderator_user))

        assert_css(".moderation-report-notice")
      end

      should "not show the report notice to regular users" do
        create(:moderation_report, model: @forum_post)
        render_forum_post(@forum_post, current_user: create(:user))

        assert_no_css(".moderation-report-notice")
      end
    end

    context "for a forum post linked by other forum posts" do
      should "show links to visible linking forum posts from most recent to least" do
        older_post = as(create(:user)) { create(:forum_post, topic: @forum_post.topic, body: "See forum ##{@forum_post.id}") }
        newer_post = as(create(:user)) { create(:forum_post, topic: @forum_post.topic, body: "Also see forum ##{@forum_post.id}") }
        render_forum_post(@forum_post, current_user: User.anonymous)

        assert_css(".forum-post-backlinks", text: /Replies:/)
        links = page.all(".forum-post-backlinks a[href^='/forum_posts/']").map(&:text)
        assert_equal(["forum ##{newer_post.id}", "forum ##{older_post.id}"], links)
      end

      should "show topic links on the topic's original post, display original posts as topics, and deduplicate with post links" do
        topic_linking_post = as(create(:user)) { create(:forum_post, body: "See topic ##{@forum_post.topic_id} and forum ##{@forum_post.id}") }
        reply = as(create(:user)) { create(:forum_post, topic: @forum_post.topic, body: "reply") }

        render_forum_post(@forum_post, original_forum_post_id: @forum_post.id, current_user: User.anonymous)
        assert_css(".forum-post-backlinks a[href='/forum_topics/#{topic_linking_post.topic_id}']", count: 1, text: "topic ##{topic_linking_post.topic_id}")

        render_forum_post(reply, original_forum_post_id: @forum_post.id, current_user: User.anonymous)
        assert_no_css(".forum-post-backlinks")
      end

      should "not show self-links" do
        as(@forum_post.creator) { @forum_post.update!(body: "See forum ##{@forum_post.id}") }
        render_forum_post(@forum_post, current_user: User.anonymous)

        assert_no_css(".forum-post-backlinks")
      end

      should "not show deleted linking forum posts even to moderators" do
        linking_post = as(create(:user)) { create(:forum_post, topic: @forum_post.topic, body: "See forum ##{@forum_post.id}") }
        as(create(:moderator_user)) { linking_post.delete! }
        assert_equal(true, linking_post.reload.is_deleted?)

        render_forum_post(@forum_post, current_user: create(:moderator_user))

        assert_no_css(".forum-post-backlinks")
      end

      should "hide linking posts from private topics from regular users but show them to moderators" do
        mod_topic = create(:mod_up_forum_topic)
        mod_post = as(create(:moderator_user)) { create(:forum_post, topic: mod_topic, body: "See forum ##{@forum_post.id}") }

        render_forum_post(@forum_post, current_user: create(:user))
        assert_no_css(".forum-post-backlinks")

        render_forum_post(@forum_post, current_user: create(:moderator_user))
        assert_css(".forum-post-backlinks a[href='/forum_topics/#{mod_post.topic_id}']", text: "topic ##{mod_post.topic_id}")
      end

      should "not truncate when only 1 reply is over the limit, and truncate when 2 or more are over" do
        linking_posts = create_list(:forum_post, ForumPostComponent::MAX_DISPLAYED_REPLIES + 1, topic: @forum_post.topic, body: "See forum ##{@forum_post.id}")

        render_forum_post(@forum_post, current_user: User.anonymous)

        assert_css(".forum-post-backlinks a[href^='/forum_posts/']", count: ForumPostComponent::MAX_DISPLAYED_REPLIES + 1)
        assert_no_css(".forum-post-backlinks a", text: /and \d+ more/)

        create(:forum_post, topic: @forum_post.topic, body: "See forum ##{@forum_post.id}")
        render_forum_post(@forum_post, current_user: User.anonymous)

        assert_css(".forum-post-backlinks a[href^='/forum_posts/']", count: ForumPostComponent::MAX_DISPLAYED_REPLIES)
        assert_css(".forum-post-backlinks a", text: "and 2 more")
        assert_css(".forum-post-backlinks a[href*='search%5Blinked_to_forum_post%5D=#{@forum_post.id}']", text: "and 2 more")
        assert_no_css(".forum-post-backlinks a[href='/forum_posts/#{linking_posts.first.id}']")
      end

      should "not count hidden or deleted replies in the remaining replies count" do
        create_list(:forum_post, ForumPostComponent::MAX_DISPLAYED_REPLIES + 2, topic: @forum_post.topic, body: "See forum ##{@forum_post.id}")
        as(create(:moderator_user)) { create(:forum_post, topic: create(:mod_up_forum_topic), body: "See forum ##{@forum_post.id}") }
        create(:forum_post, topic: @forum_post.topic, body: "See forum ##{@forum_post.id}", is_deleted: true)

        render_forum_post(@forum_post, current_user: create(:user))

        assert_css(".forum-post-backlinks a[href^='/forum_posts/']", count: ForumPostComponent::MAX_DISPLAYED_REPLIES)
        assert_css(".forum-post-backlinks a", text: "and 2 more")
      end
    end
  end
end
