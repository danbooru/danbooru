require "application_system_test_case"

class CommentVotesTooltipSystemTest < ApplicationSystemTestCase
  run_in :chromium, :firefox, :webkit

  context "The comment votes tooltip" do
    should "show the comment's votes to moderators" do
      comment = create(:comment)
      create(:comment_vote, comment: comment, score: 1, user: create(:user, name: "commentvoter"))

      fast_signin(create(:moderator_user))
      visit comment_path(comment)
      find(".comment-score").hover
      assert_selector ".comment-votes-tooltip", text: "commentvoter"
    end
  end
end
