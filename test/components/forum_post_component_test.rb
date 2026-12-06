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

    context "for a forum post updated by the author" do
      should "show the author's name to everyone" do
        @forum_post = as(create(:user)) { create(:forum_post, created_at: 10.minutes.ago) }
        as(@forum_post.creator) { @forum_post.update!(body: "New body") }

        render_forum_post(@forum_post, current_user: create(:user))

        assert_css("article .edit-notice .user", text: @forum_post.creator.pretty_name)
      end
    end

    context "for a forum post with moderation reports" do
      should "show the report notice to moderators" do
        create(:moderation_report, model: @forum_post)
        render_forum_post(@forum_post, current_user: create(:moderator_user))

        assert_css(".moderation-report-notice")
      end

      should "not show the report notice to regular users" do
        render_forum_post(@forum_post, current_user: create(:user))

        assert_no_css(".moderation-report-notice")
      end
    end
  end
end
