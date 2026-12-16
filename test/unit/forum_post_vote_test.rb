require "test_helper"

class ForumPostVoteTest < ActiveSupport::TestCase
  context "A forum post vote" do
    context "during validation" do
      subject { create(:forum_post_vote) }

      should validate_inclusion_of(:score).in_array([-1, 0, 1]).with_message("must be 1, 0, or -1")
      should validate_uniqueness_of(:creator_id).scoped_to(:forum_post_id)
    end
  end
end
