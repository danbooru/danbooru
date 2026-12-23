require "test_helper"

class CommentVoteTest < ActiveSupport::TestCase
  context "A CommentVote" do
    setup do
      @user = create(:user)
      @comment = as(@user) { create(:comment) }
    end

    context "during validation" do
      subject { build(:comment_vote, comment: as(@user) { create(:comment) }) }

      should validate_inclusion_of(:score).in_array([-1, 1]).with_message("must be 1 or -1")
      should_not allow_value(0).for(:score).with_message("must be 1 or -1")
      should_not allow_value("1abc").for(:score).with_message("must be 1 or -1")
      should_not allow_value("1.9").for(:score).with_message("must be 1 or -1")
      should_not allow_value(true).for(:score).with_message("must be 1 or -1")
    end

    should "not allow duplicate active votes" do
      v1 = create(:comment_vote, comment: @comment, user: @user, is_deleted: true)
      create(:comment_vote, comment: @comment, user: @user)

      assert_raise(ActiveRecord::RecordNotUnique) do
        v1.assign_attributes(is_deleted: false, updater: @user)
        v1.save(validate: false)
      end
    end

    should "allow creating duplicate deleted votes" do
      v1 = create(:comment_vote, comment: @comment, user: @user)
      v2 = create(:comment_vote, comment: @comment, user: @user, is_deleted: true)
      v3 = create(:comment_vote, comment: @comment, user: @user, is_deleted: true)

      assert_equal(false, v1.reload.is_deleted?)
      assert_equal(true, v2.reload.is_deleted?)
      assert_equal(true, v3.reload.is_deleted?)
    end

    should "replace the user's existing vote" do
      v1 = create(:comment_vote, comment: @comment, user: @user, score: 1)
      v2 = create(:comment_vote, comment: @comment, user: @user, score: -1)

      assert_equal(true, v1.reload.is_deleted?)
      assert_equal(false, v2.reload.is_deleted?)
      assert_equal(-1, @comment.reload.score)
    end

    should "not allow undeleting a vote when the user has another active vote on the comment" do
      deleted_vote = create(:comment_vote, comment: @comment, user: @user, is_deleted: true)
      create(:comment_vote, comment: @comment, user: @user)
      deleted_vote.is_deleted = false

      assert_equal(false, deleted_vote.valid?)
      assert_equal(["have already voted for this comment"], deleted_vote.errors[:user])
    end

    context "creating" do
      context "an upvote" do
        should "increment the comment's score" do
          create(:comment_vote, comment: @comment, score: 1)

          assert_equal(1, @comment.reload.score)
        end
      end

      context "a downvote" do
        should "decrement the comment's score" do
          create(:comment_vote, comment: @comment, score: -1)

          assert_equal(-1, @comment.reload.score)
        end
      end
    end

    context "undeleting" do
      should "restore the comment's score" do
        vote = create(:comment_vote, comment: @comment, score: -1)
        vote.soft_delete!(updater: vote.user)
        vote.undelete!(updater: vote.user)

        assert_equal(-1, @comment.reload.score)
        assert_equal(false, vote.reload.is_deleted?)
      end
    end

    context "soft deleting" do
      context "an upvote" do
        should "decrement the comment's score" do
          vote = create(:comment_vote, comment: @comment, score: 1)
          assert_equal(1, @comment.reload.score)

          vote.soft_delete(updater: vote.user)
          assert_equal(0, @comment.reload.score)
          assert_equal(true, vote.is_deleted?)
        end
      end

      context "a downvote" do
        should "increment the comment's score" do
          vote = create(:comment_vote, comment: @comment, score: -1)
          assert_equal(-1, @comment.reload.score)

          vote.soft_delete(updater: vote.user)
          assert_equal(0, @comment.reload.score)
          assert_equal(true, vote.is_deleted?)
        end
      end

      context "the same vote more than once" do
        should "not change the score more than once" do
          vote1 = create(:comment_vote, comment: @comment, score: 1)
          vote2 = CommentVote.find(vote1.id)

          assert_equal(1, @comment.reload.score)

          vote1.locked_update(is_deleted: true, updater: vote1.user)
          vote2.locked_update(is_deleted: true, updater: vote2.user)

          assert_equal(0, @comment.reload.score)
        end
      end
    end
  end
end
