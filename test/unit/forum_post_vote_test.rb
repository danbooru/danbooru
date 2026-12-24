require "test_helper"

class ForumPostVoteTest < ActiveSupport::TestCase
  context "A forum post vote" do
    should "know whether it's an upvote, downvote, or meh vote" do
      up = build(:forum_post_vote, score: 1)
      assert_equal(["up", true, false, false], [up.vote_type, up.up?, up.down?, up.meh?])

      down = build(:forum_post_vote, score: -1)
      assert_equal(["down", false, true, false], [down.vote_type, down.up?, down.down?, down.meh?])

      meh = build(:forum_post_vote, score: 0)
      assert_equal(["meh", false, false, true], [meh.vote_type, meh.up?, meh.down?, meh.meh?])
    end

    context "during validation" do
      subject { create(:forum_post_vote) }

      should validate_inclusion_of(:score).in_array([-1, 0, 1]).with_message("must be 1, 0, or -1")
      should_not allow_value("1abc").for(:score).with_message("must be 1, 0, or -1")
      should_not allow_value("1.9").for(:score).with_message("must be 1, 0, or -1")
      should_not allow_value(true).for(:score).with_message("must be 1, 0, or -1")
      should validate_uniqueness_of(:creator_id).scoped_to(:forum_post_id)
    end
  end
end
