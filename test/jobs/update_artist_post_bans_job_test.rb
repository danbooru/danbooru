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
        2.times { UpdateArtistPostBansJob.perform_now(@artist, @admin, name: "artist1", is_banned: true) }
      end

      assert_equal(true, @post.reload.is_banned?)
      assert_equal(false, @other_post.reload.is_banned?)
      assert_equal(@admin, ModAction.post_ban.last.creator)
      assert_equal(@post, ModAction.post_ban.last.subject)
    end

    should "unban the artist's banned posts as the given user" do
      assert_difference("ModAction.post_unban.count", 1) do
        2.times { UpdateArtistPostBansJob.perform_now(@artist, @admin, name: "artist1", is_banned: false) }
      end

      assert_equal(false, @banned_post.reload.is_banned?)
      assert_equal(@admin, ModAction.post_unban.last.creator)
      assert_equal(@banned_post, ModAction.post_unban.last.subject)
    end

    should "not ban the posts if the artist was unbanned before the job ran" do
      UpdateArtistPostBansJob.perform_now(@artist, @admin, name: "artist1", is_banned: true)

      assert_equal(false, @post.reload.is_banned?)
    end

    should "not unban the posts if the artist was banned again before the job ran" do
      @artist.update!(is_banned: true)
      UpdateArtistPostBansJob.perform_now(@artist, @admin, name: "artist1", is_banned: false)

      assert_equal(true, @banned_post.reload.is_banned?)
    end

    should "unban the original posts if the artist was renamed before the job ran" do
      create(:tag, name: "artist3", category: Tag.categories.artist)
      other_banned_post = create(:post, tag_string: "artist3", is_banned: true)
      @artist.update!(is_banned: true)
      @artist.unban!(@admin)
      CurrentUser.scoped(create(:user)) { @artist.update!(name: "artist3") }
      perform_enqueued_jobs(only: UpdateArtistPostBansJob)

      assert_equal(false, @banned_post.reload.is_banned?)
      assert_equal(true, other_banned_post.reload.is_banned?)
    end

    should "ban the posts if the artist was merged into another artist before the job ran" do
      new_artist = create(:artist, name: "artist3")
      new_post = create(:post, tag_string: "artist3")
      @artist.ban!(@admin)
      TagMover.new("artist1", "artist3").move!
      perform_enqueued_jobs(only: UpdateArtistPostBansJob)

      assert_equal(true, new_artist.reload.is_banned?)
      assert_equal("artist3", @post.reload.tag_string)
      assert_equal(true, @post.is_banned?)
      assert_equal(true, new_post.reload.is_banned?)
    end

    should "ban the posts if the artist's tag was moved before the job ran" do
      @artist.ban!(@admin)
      TagMover.new("artist1", "artist3").move!
      perform_enqueued_jobs(only: UpdateArtistPostBansJob)

      assert_equal("artist3", @artist.reload.name)
      assert_equal(true, @post.reload.is_banned?)
    end

    should "not change the posts when moving the tag of an artist that isn't banned" do
      TagMover.new("artist1", "artist3").move!

      assert_no_enqueued_jobs(only: UpdateArtistPostBansJob)
      assert_equal(false, @post.reload.is_banned?)
      assert_equal(true, @banned_post.reload.is_banned?)
    end
  end
end
