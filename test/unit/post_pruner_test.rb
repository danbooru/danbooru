require "test_helper"

class PostPrunerTest < ActiveSupport::TestCase
  context "PostPruner" do
    context "for a pending post" do
      should "prune expired posts" do
        @post = create(:pending_post, created_at: 5.days.ago)
        PostPruner.prune!

        assert_equal(true, @post.reload.is_deleted?)
        assert_equal(false, @post.is_pending?)

        assert_equal(1, @post.flags.size)
        assert_equal("Unapproved in three days", @post.flags.last.reason)
      end

      should "prune expired posts that are banned and have restricted tags" do
        @post = create(:pending_post, created_at: 5.days.ago, is_banned: true, tag_string: "loli")
        PostPruner.prune!

        assert_equal(true, @post.reload.is_deleted?)
        assert_equal(false, @post.is_pending?)
        assert_equal(["Unapproved in three days"], @post.flags.pluck(:reason))
      end

      should "not delete a post approved after it was loaded" do
        @post = create(:pending_post, created_at: 5.days.ago)
        @stale_post = Post.find(@post.id)
        create(:post_approval, post: @post)
        @stale_post.delete!("Unapproved in three days", user: User.system)

        assert_equal("active", @post.reload.status)
        assert_equal(0, @post.flags.size)
      end
    end

    context "for a flagged post" do
      should "prune expired flags" do
        @post = create(:post, created_at: 4.weeks.ago)
        @flag = create(:post_flag, post: @post, created_at: 5.days.ago)
        PostPruner.prune!

        assert_equal(true, @post.reload.is_deleted?)
        assert_equal(false, @post.is_pending?)
        assert_equal(false, @post.is_flagged?)
        assert_equal(true, @flag.reload.succeeded?)

        assert_equal(2, @post.flags.size)
        assert_equal("Unapproved in three days after returning to moderation queue", @post.flags.last.reason)
      end

      should "not delete a post approved after it was loaded" do
        @post = create(:post, created_at: 4.weeks.ago)
        create(:post_flag, post: @post, created_at: 5.days.ago)
        @stale_post = Post.find(@post.id)
        create(:post_approval, post: @post)
        @stale_post.delete!("Unapproved in three days after returning to moderation queue", user: User.system)

        assert_equal("active", @post.reload.status)
        assert_equal(1, @post.flags.size)
      end

      should "not prune unexpired flags" do
        @post = create(:post, created_at: 4.weeks.ago)
        @flag = create(:post_flag, post: @post, created_at: 1.day.ago)
        PostPruner.prune!

        assert_equal(false, @post.reload.is_deleted?)
        assert_equal(false, @post.is_pending?)
        assert_equal(true, @post.is_flagged?)
        assert_equal(true, @flag.reload.pending?)

        assert_equal(1, @post.flags.size)
      end

      should "leave the status of old flags unchanged" do
        @post = create(:post, created_at: 4.weeks.ago)
        @flag1 = create(:post_flag, post: @post, created_at: 3.weeks.ago, status: :succeeded)
        @flag2 = create(:post_flag, post: @post, created_at: 2.weeks.ago, status: :rejected)
        @flag3 = create(:post_flag, post: @post, created_at: 1.week.ago, status: :pending)

        assert_equal(true, @post.is_flagged?)
        PostPruner.prune!

        assert_equal(true, @post.reload.is_deleted?)
        assert_equal(false, @post.is_pending?)
        assert_equal(false, @post.is_flagged?)

        assert_equal(true, @flag1.reload.succeeded?)
        assert_equal(true, @flag2.reload.rejected?)
        assert_equal(true, @flag3.reload.succeeded?)
      end
    end

    context "for an appealed post" do
      should "prune expired appeals" do
        @post = create(:deleted_post, created_at: 4.weeks.ago)
        @appeal = create(:post_appeal, post: @post, created_at: 5.days.ago)
        PostPruner.prune!

        assert_equal(false, @post.reload.is_pending?)
        assert_equal(false, @post.is_flagged?)
        assert_equal(true, @post.is_deleted?)
        assert_equal(true, @appeal.reload.rejected?)

        assert_equal(1, @post.flags.size)
        assert_equal("Unapproved in three days after returning to moderation queue", @post.flags.last.reason)
      end

      should "not delete an appealed post approved after it was loaded" do
        @post = create(:deleted_post, created_at: 4.weeks.ago)
        create(:post_appeal, post: @post, created_at: 5.days.ago)
        @stale_post = Post.find(@post.id)
        create(:post_approval, post: @post)
        @stale_post.delete!("Unapproved in three days after returning to moderation queue", user: User.system)

        assert_equal("active", @post.reload.status)
        assert_equal(0, @post.flags.size)
      end

      should "not prune unexpired appeals" do
        @post = create(:deleted_post, created_at: 4.weeks.ago)
        @appeal = create(:post_appeal, post: @post, created_at: 1.day.ago)
        PostPruner.prune!

        assert_equal(false, @post.reload.is_pending?)
        assert_equal(false, @post.is_flagged?)
        assert_equal(true, @post.is_deleted?)
        assert_equal(true, @appeal.reload.pending?)

        assert_equal(0, @post.flags.size)
      end

      should "leave the status of old appeals unchanged" do
        @post = create(:deleted_post, created_at: 4.weeks.ago)
        @appeal1 = create(:post_appeal, post: @post, created_at: 3.weeks.ago, status: :succeeded)
        @appeal2 = create(:post_appeal, post: @post, created_at: 2.weeks.ago, status: :rejected)
        @appeal3 = create(:post_appeal, post: @post, created_at: 1.week.ago, status: :pending)
        PostPruner.prune!

        assert_equal(true, @post.reload.is_deleted?)
        assert_equal(false, @post.is_pending?)
        assert_equal(false, @post.is_flagged?)

        assert_equal(true, @appeal1.reload.succeeded?)
        assert_equal(true, @appeal2.reload.rejected?)
        assert_equal(false, @appeal3.reload.pending?)
      end
    end
  end
end
