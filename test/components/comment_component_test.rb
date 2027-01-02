require "test_helper"

class CommentComponentTest < ViewComponent::TestCase
  def render_comment(comment, current_user: User.anonymous, **options)
    as(current_user) do
      render_inline(CommentComponent.new(comment: comment, current_user: current_user, **options))
    end
  end

  context "The CommentComponent" do
    setup do
      @comment = as(create(:user)) { create(:comment) }
    end

    context "for a regular comment" do
      should "render for Anonymous" do
        render_comment(@comment, current_user: User.anonymous)

        assert_css("article#comment_#{@comment.id}")
      end

      should "render for a Member" do
        render_comment(@comment, current_user: create(:user))

        assert_css("article#comment_#{@comment.id}")
      end

      should "tell search engines not to follow the Copy Link link" do
        render_comment(@comment)

        assert_css(".comment-copy-link[rel=nofollow]", visible: :all)
      end
    end

    context "for a deleted comment" do
      setup do
        @deleted_comment = as(create(:user)) { create(:comment, is_deleted: true) }
      end

      should "hide the creator and body for a Member" do
        render_comment(@deleted_comment, current_user: User.anonymous)

        assert_css("article[data-is-dimmed=true]")
        assert_css("article .author-name", text: "[deleted]")
        assert_css("article .body p", text: "[deleted]")
      end

      should "show the creator to the commenter themselves" do
        render_comment(@deleted_comment, current_user: @deleted_comment.creator)

        assert_css("article[data-is-dimmed=true]")
        assert_css("article .author-name", text: @deleted_comment.creator.name)
        assert_css("article .body p", text: "[deleted]")
      end

      should "be visible for a Moderator" do
        render_comment(@deleted_comment, current_user: create(:moderator_user))

        assert_css("article[data-is-dimmed=true]")
        assert_css("article .author-name", text: @deleted_comment.creator.pretty_name)
        assert_css("article .body p", text: @deleted_comment.body)
      end

      should "only show the vote buttons to moderators" do
        render_comment(@deleted_comment, current_user: create(:user))
        assert_no_css(".comment-votes")

        render_comment(@deleted_comment, current_user: create(:moderator_user))
        assert_css(".comment-votes")
      end
    end

    context "for a comment by a banned user" do
      should "only show the ban link to moderators once the ban has expired" do
        create(:ban, user: @comment.creator, duration: 1.day)

        render_comment(@comment, current_user: create(:moderator_user))
        assert_no_css("a", text: "Ban User")

        travel_to(2.days.from_now) do
          @comment.creator.reload
          render_comment(@comment, current_user: create(:moderator_user))
          assert_css("a", text: "Ban User")
        end
      end
    end

    context "for a comment with moderation reports" do
      should "show the report notice to moderators" do
        create(:moderation_report, model: @comment)
        render_comment(@comment, current_user: create(:moderator_user))

        assert_css(".moderation-report-notice")
      end

      should "not show the report notice to regular users" do
        create(:moderation_report, model: @comment)
        render_comment(@comment, current_user: create(:user))

        assert_no_css(".moderation-report-notice")
      end
    end

    context "for a comment updated by a moderator" do
      setup do
        @moderator = create(:moderator_user)
        @comment.update!(body: "edited", updater: @moderator)
      end

      should "show the moderator's name to other moderators" do
        render_comment(@comment, current_user: create(:moderator_user))

        assert_css("article .edit-notice .user", text: @moderator.pretty_name)
      end

      should "not show the moderator's name to a member" do
        render_comment(@comment, current_user: create(:user))

        assert_css("article .edit-notice", text: /Updated\s+by a moderator/)
        assert_no_css("article .edit-notice .user")
      end
    end

    context "for a downvoted comment" do
      setup do
        @user = create(:user, comment_threshold: -8)
      end

      context "that is thresholded" do
        should "hide the comment" do
          as(@user) { @comment.update!(score: -9) }
          render_comment(@comment, current_user: @user)

          assert_css("article.comment[data-is-thresholded=true]")
          assert_css("article.comment[data-is-dimmed=true]")
          assert_css("article.comment .unhide-comment-link")
        end

        should "hide comments at or below the user's threshold" do
          as(@user) { @comment.update!(score: 0) }

          render_comment(@comment, current_user: create(:user, comment_threshold: 5))
          assert_css("article.comment[data-is-thresholded=true]")

          render_comment(@comment, current_user: create(:user, comment_threshold: 0))
          assert_css("article.comment[data-is-thresholded=true]")

          render_comment(@comment, current_user: create(:user, comment_threshold: -1))
          assert_css("article.comment[data-is-thresholded=false]")
        end

        should "hide comments at or below -8 for logged out users" do
          as(@user) { @comment.update!(score: -8) }
          render_comment(@comment, current_user: User.anonymous)
          assert_css("article.comment[data-is-thresholded=true]")

          as(@user) { @comment.update!(score: -7) }
          render_comment(@comment, current_user: User.anonymous)
          assert_css("article.comment[data-is-thresholded=false]")
        end

        should "not hide the comment if it's sticky" do
          as(@user) { @comment.update!(score: -9, is_sticky: true) }
          render_comment(@comment, current_user: @user)

          assert_css("article.comment[data-is-thresholded=false]")
          assert_css("article.comment[data-is-dimmed=false]")
        end
      end

      context "that is dimmed" do
        should "dim the comment" do
          as(@user) { @comment.update!(score: -5) }
          render_comment(@comment, current_user: @user)

          assert_css("article.comment[data-is-thresholded=false]")
          assert_css("article.comment[data-is-dimmed=true]")
        end
      end
    end

    context "for a comment with a deleted vote" do
      should "not treat the vote as active" do
        @user = create(:user)
        @vote = create(:comment_vote, user: @user, comment: @comment, is_deleted: true, score: 1)
        render_comment(@comment, current_user: @user)

        assert_css("article.comment[data-is-upvoted=false]")
        assert_css("article.comment .comment-upvote-link.inactive-link")
      end
    end
  end
end
