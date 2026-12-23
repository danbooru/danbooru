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
