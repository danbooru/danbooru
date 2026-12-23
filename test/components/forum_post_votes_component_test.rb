require "test_helper"

class ForumPostVotesComponentTest < ViewComponent::TestCase
  def render_forum_post_votes(forum_post, current_user:)
    render_inline(ForumPostVotesComponent.new(forum_post: forum_post, current_user: current_user))
  end

  context "The ForumPostVotesComponent" do
    setup do
      @user = create(:user)
      @bur = create(:bulk_update_request)
      @forum_post = @bur.forum_post
    end

    context "for a user who hasn't voted" do
      should "show the vote buttons and the existing votes" do
        create(:forum_post_vote, forum_post: @forum_post, score: -1)
        render_forum_post_votes(@forum_post, current_user: @user)

        assert_css(".vote-buttons a", count: 3)
        assert_css(".vote-score-down.chip-red")
        assert_no_css("a[data-method='delete']")
      end
    end

    context "for a user who has voted" do
      should "show their vote first, with a link to remove it" do
        create(:forum_post_vote, forum_post: @forum_post, score: 1)
        vote = create(:forum_post_vote, forum_post: @forum_post, creator: @user, score: 0)
        render_forum_post_votes(@forum_post, current_user: @user)

        assert_no_css(".vote-buttons")
        assert_css(".vote-score-meh.chip-yellow:first-child a[data-method='delete'][href='/forum_post_votes/#{vote.id}.js']")
        assert_css(".vote-score-up.chip-green")
        assert_css("a[data-method='delete']", count: 1)
      end
    end

    context "for a user who can't vote" do
      should "only show the existing votes" do
        create(:forum_post_vote, forum_post: @forum_post, score: 1)
        render_forum_post_votes(@forum_post, current_user: User.anonymous)

        assert_css(".vote-score-up")
        assert_no_css(".vote-buttons")
      end

      should "show nothing when there are no votes" do
        render_forum_post_votes(@forum_post, current_user: User.anonymous)

        assert_no_css(".forum-post-votes")
      end
    end

    context "for a BUR that is no longer pending" do
      should "not let users vote or remove their vote" do
        create(:forum_post_vote, forum_post: @forum_post, creator: @user, score: 1)
        @bur.update!(status: :rejected)
        render_forum_post_votes(@forum_post.reload, current_user: @user)

        assert_css(".vote-score-up")
        assert_no_css(".vote-buttons")
        assert_no_css("a[data-method='delete']")
      end
    end
  end
end
