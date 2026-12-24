require "test_helper"

class PostVotesTooltipComponentTest < ViewComponent::TestCase
  context "The PostVotesTooltipComponent" do
    should "render vote totals and voters" do
      post = create(:post)

      create(:post_vote, post: post, score: 1)
      create(:post_vote, post: post, score: -1)

      render_inline(PostVotesTooltipComponent.new(post: post.reload, current_user: create(:admin_user)))

      assert_css(".post-votes-tooltip")
      assert_css(".post-voters .post-voter", count: 2)
      assert_text("+1 / -1")
    end

    should "show the percentage of upvotes" do
      post = create(:post)
      create_list(:post_vote, 2, post: post, score: 1)
      create(:post_vote, post: post, score: -1)

      render_inline(PostVotesTooltipComponent.new(post: post.reload, current_user: create(:user)))
      assert_text("+2 / -1 (66.7%)")
    end

    should "not show a percentage for posts without votes" do
      render_inline(PostVotesTooltipComponent.new(post: create(:post), current_user: create(:user)))

      assert_text("+0 / -0")
      assert_no_text("%")
    end

    should "hide private positive voter names from non-admins" do
      post = create(:post)
      private_voter = create(:gold_user, enable_private_favorites: true)

      create(:post_vote, post: post, user: private_voter, score: 1)

      render_inline(PostVotesTooltipComponent.new(post: post.reload, current_user: create(:user)))

      assert_css(".post-votes-tooltip")
      assert_text("+1 / -0")
      assert_css(".post-voter i.align-middle", text: "hidden")
      assert_no_css(".post-voter a")
      assert_no_text(private_voter.pretty_name)
    end

    should "hide downvoter names from other non-admin users" do
      post = create(:post)
      downvoter = create(:gold_user)

      create(:post_vote, post: post, user: downvoter, score: -1)

      render_inline(PostVotesTooltipComponent.new(post: post.reload, current_user: create(:user)))

      assert_css(".post-votes-tooltip")
      assert_text("+0 / -1")
      assert_css(".post-voter i.align-middle", text: "hidden")
      assert_no_css(".post-voter a")
      assert_no_text(downvoter.pretty_name)
    end
  end
end
