require "application_system_test_case"

class PostVotesTooltipSystemTest < ApplicationSystemTestCase
  run_in :chromium, :firefox, :webkit

  context "The post votes tooltip" do
    should "show the post's votes" do
      post = create(:post)
      create(:post_vote, post: post, score: 1)

      visit post_path(post)
      find("#post-info-score .post-score a").hover
      assert_selector ".post-votes-tooltip", text: "+1 / -0"
    end
  end
end
