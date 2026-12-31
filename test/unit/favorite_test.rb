require "test_helper"

class FavoriteTest < ActiveSupport::TestCase
  setup do
    @user1 = create(:user)
    @user2 = create(:user)
    @p1 = create(:post)
    @p2 = create(:post)
  end

  context "Favorites: " do
    context "removing a favorite" do
      should "update the post and user favorite counts" do
        @user1 = create(:restricted_user)
        Favorite.create!(post: @p1, user: @user1)

        assert_equal(1, @user1.reload.favorite_count)
        assert_equal(1, @p1.reload.fav_count)
        assert_equal(0, @p1.reload.score)
        assert_equal(false, PostVote.positive.exists?(post: @p1, user: @user1))

        Favorite.destroy_by(post: @p1, user: @user1)

        assert_equal(0, @user1.reload.favorite_count)
        assert_equal(0, @p1.reload.fav_count)
      end

      should "remove the upvote if the user could vote" do
        @user = create(:gold_user)
        @vote = create(:post_vote, post: @p1, user: @user, score: 1)
        Favorite.create!(post: @p1, user: @user)

        assert_equal(1, @user.reload.favorite_count)
        assert_equal(1, @p1.reload.fav_count)
        assert_equal(1, @p1.reload.score)
        assert(PostVote.positive.exists?(post: @p1, user: @user))

        Favorite.destroy_by(post: @p1, user: @user)

        assert_equal(0, @user.reload.favorite_count)
        assert_equal(0, @p1.reload.fav_count)
        assert_equal(0, @p1.reload.score)
        assert_equal(false, PostVote.active.positive.exists?(post: @p1, user: @user))
        assert_equal(true, PostVote.deleted.positive.exists?(post: @p1, user: @user))
      end

      should "only subtract the favorite from the counts once if it was already removed" do
        @user = create(:gold_user)
        favorite = Favorite.create!(post: @p1, user: @user)
        stale_favorite = Favorite.find(favorite.id)
        assert_equal([1, 1, 1], [@p1.reload.fav_count, @p1.score, @user.reload.favorite_count])

        favorite.destroy
        assert_equal([0, 0, 0], [@p1.reload.fav_count, @p1.score, @user.reload.favorite_count])

        stale_favorite.destroy
        assert_equal([0, 0, 0], [@p1.reload.fav_count, @p1.score, @user.reload.favorite_count])
      end

      should "not subtract the upvote twice if the vote was deleted concurrently" do
        @user = create(:gold_user)
        favorite = Favorite.create!(post: @p1, user: @user)
        vote = PostVote.find_by!(post: @p1, user: @user)
        stale_vote = PostVote.find(vote.id)

        assert_equal(1, @p1.reload.score)
        assert_equal(1, @p1.up_score)

        vote.locked_update(is_deleted: true, updater: @user)
        assert_equal(0, @p1.reload.score)
        assert_equal(0, @p1.up_score)

        PostVote.stubs(:active).returns(stub(positive: stub(find_by: stale_vote)))
        favorite.destroy!

        assert_equal(0, @p1.reload.score)
        assert_equal(0, @p1.up_score)
      end
    end

    context "adding a favorite" do
      should "not upvote the post if the user can't vote" do
        @user1 = create(:restricted_user)
        Favorite.create!(post: @p1, user: @user1)

        assert_equal(1, @user1.reload.favorite_count)
        assert_equal(1, @p1.reload.fav_count)
        assert_equal(0, @p1.reload.score)
        assert_equal(false, PostVote.positive.exists?(post: @p1, user: @user1))
      end

      should "upvote the post if the user can vote" do
        @user = create(:gold_user)
        Favorite.create!(post: @p1, user: @user)

        assert_equal(1, @user.reload.favorite_count)
        assert_equal(1, @p1.reload.fav_count)
        assert_equal(1, @p1.reload.score)
        assert(PostVote.positive.exists?(post: @p1, user: @user))
      end

      should "convert a downvote into an upvote if the post was downvoted" do
        @user = create(:gold_user)
        @vote = create(:post_vote, post: @p1, user: @user, score: -1)

        assert_equal(-1, @p1.reload.score)
        Favorite.create!(post: @p1, user: @user)

        assert_equal(1, @user.reload.favorite_count)
        assert_equal(1, @p1.reload.fav_count)
        assert_equal(1, @p1.reload.score)
        assert(PostVote.active.positive.exists?(post: @p1, user: @user))
        assert(PostVote.deleted.negative.exists?(post: @p1, user: @user))
      end

      should "not allow duplicate favorites" do
        @f1 = Favorite.create(post: @p1, user: @user1)
        @f2 = Favorite.create(post: @p1, user: @user1)

        assert_equal(["You have already favorited this post"], @f2.errors.full_messages)
        assert_equal(1, @user1.reload.favorite_count)
        assert_equal(1, @p1.reload.fav_count)
        assert_equal(1, @p1.reload.score)
      end
    end
  end
end
