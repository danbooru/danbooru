require "application_system_test_case"

class ForumPostVotesSystemTest < ApplicationSystemTestCase
  run_in :chromium, :firefox, :webkit

  context "The forum post votes page:" do
    context "the unvote link" do
      should "remove the user's vote" do
        user = create(:user, created_at: 1.month.ago)
        bur = create(:bulk_update_request, user: user)
        vote = create(:forum_post_vote, forum_post: bur.forum_post, creator: user, score: 1)

        fast_signin user
        visit forum_post_votes_path
        click_link "unvote"

        assert_notice "Unvoted"
        assert_equal false, ForumPostVote.exists?(vote.id)
      end
    end
  end
end
