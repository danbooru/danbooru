require "test_helper"

class UpdateArtistPostBansJobTest < ActiveJob::TestCase
  context "UpdateArtistPostBansJob" do
    setup do
      @admin = create(:admin_user)
      @artist = create(:artist, name: "artist1")
      @post = create(:post, tag_string: "artist1")
      @banned_post = create(:post, tag_string: "artist1", is_banned: true)
      @other_post = create(:post, tag_string: "artist2")
    end

    should "ban the artist's unbanned posts as the given user" do
      @artist.update!(is_banned: true)

      assert_difference("ModAction.post_ban.count", 1) do
        2.times { UpdateArtistPostBansJob.perform_now(@artist, @admin, is_banned: true) }
      end

      assert_equal(true, @post.reload.is_banned?)
      assert_equal(false, @other_post.reload.is_banned?)
      assert_equal(@admin, ModAction.post_ban.last.creator)
      assert_equal(@post, ModAction.post_ban.last.subject)
    end

    should "unban the artist's banned posts as the given user" do
      assert_difference("ModAction.post_unban.count", 1) do
        2.times { UpdateArtistPostBansJob.perform_now(@artist, @admin, is_banned: false) }
      end

      assert_equal(false, @banned_post.reload.is_banned?)
      assert_equal(@admin, ModAction.post_unban.last.creator)
      assert_equal(@banned_post, ModAction.post_unban.last.subject)
    end

    should "not ban the posts if the artist was unbanned before the job ran" do
      UpdateArtistPostBansJob.perform_now(@artist, @admin, is_banned: true)

      assert_equal(false, @post.reload.is_banned?)
    end

    should "not unban the posts if the artist was banned again before the job ran" do
      @artist.update!(is_banned: true)
      UpdateArtistPostBansJob.perform_now(@artist, @admin, is_banned: false)

      assert_equal(true, @banned_post.reload.is_banned?)
    end
  end
end
