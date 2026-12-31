require "test_helper"

class UploadLimitTest < ActiveSupport::TestCase
  context "Upload limits:" do
    setup do
      @user = create(:user, upload_points: 1000, created_at: 2.weeks.ago)
      @approver = create(:moderator_user)
    end

    context "a pending post that is deleted" do
      should "decrease the uploader's upload points" do
        @post = create(:pending_post, uploader: @user, created_at: 7.days.ago)
        assert_equal(1000, @user.reload.upload_points)

        PostPruner.prune!
        assert_equal(967, @user.reload.upload_points)
      end
    end

    context "a pending post that is deleted by an approver" do
      should "only subtract the deletion penalty from the uploader's current upload points" do
        @user.update!(upload_points: 2000)
        @post = create(:pending_post, uploader: @user)

        as(@approver) { @post.delete!("bad", user: @approver) }

        assert_equal(2000 + UploadLimit.upload_value(2000, true), @user.reload.upload_points)
      end

      should "subtract the penalty for each post when the uploader was loaded before the other post was deleted" do
        post1 = Post.find(create(:pending_post, uploader: @user).id)
        post2 = Post.find(create(:pending_post, uploader: @user).id)
        assert_equal([1000, 1000], [post1.uploader.upload_points, post2.uploader.upload_points])

        post1.delete!("bad", user: @approver)
        post2.delete!("bad", user: @approver)

        assert_equal(1000 - 33 - 33, @user.reload.upload_points)
      end
    end

    context "a new post that is deleted within the first 3 days" do
      should "cost the uploader 5 upload slots" do
        @post = create(:deleted_post, uploader: @user, created_at: 1.day.ago)

        assert_equal(5, @user.upload_limit.used_upload_slots)
      end
    end

    context "a pending post that is approved" do
      should "increase the uploader's upload points" do
        @post = create(:pending_post, uploader: @user, created_at: 7.days.ago)
        assert_equal(1000, @user.reload.upload_points)

        create(:post_approval, post: @post, user: @approver)
        assert_equal(1010, @user.reload.upload_points)
      end

      should "not increase the uploader's upload points beyond the maximum" do
        @user.update!(upload_points: UploadLimit::MAXIMUM_POINTS)

        @post = create(:pending_post, uploader: @user, created_at: 7.days.ago)
        assert_equal(UploadLimit::MAXIMUM_POINTS, @user.reload.upload_points)

        create(:post_approval, post: @post, user: @approver)
        assert_equal(UploadLimit::MAXIMUM_POINTS, @user.reload.upload_points)
      end
    end

    context "an approved post that is deleted" do
      should "decrease the uploader's upload points" do
        @post = create(:pending_post, uploader: @user)
        assert_equal(1000, @user.reload.upload_points)

        create(:post_approval, post: @post, user: @approver)
        assert_equal(1010, @user.reload.upload_points)

        as(@approver) { @post.delete!("bad") }
        assert_equal(967, @user.reload.upload_points)
      end
    end

    context "a deleted post that is undeleted" do
      should "increase the uploader's upload points" do
        @post = create(:post, uploader: @user)
        as(@approver) { @post.delete!("bad") }
        assert_equal(967, @user.reload.upload_points)

        create(:post_approval, post: @post, user: @approver)
        assert_equal(1010, @user.reload.upload_points)
      end
    end

    context "an appealed post that is undeleted" do
      should "increase the uploader's upload points" do
        @post = create(:post, uploader: @user)

        as(@approver) { @post.delete!("bad") }
        assert_equal(967, @user.reload.upload_points)

        @appeal = create(:post_appeal, post: @post)
        create(:post_approval, post: @post, user: @approver)

        assert_equal(true, @appeal.reload.succeeded?)
        assert_equal(false, @post.reload.is_deleted?)
        assert_equal(1010, @user.reload.upload_points)
      end
    end

    context "an appealed post that is rejected" do
      should "not decrease the uploader's upload points" do
        @post = create(:post, uploader: @user)

        as(@approver) { @post.delete!("bad") }
        assert_equal(967, @user.reload.upload_points)

        @appeal = create(:post_appeal, post: @post)
        travel(4.days) { PostPruner.prune! }

        assert_equal(true, @appeal.reload.rejected?)
        assert_equal(true, @post.reload.is_deleted?)
        assert_equal(967, @user.reload.upload_points)
      end
    end

    context "a user who hasn't uploaded before" do
      should "be limited to 5 upload slots in the first hour" do
        assert_equal(5, @user.upload_limit.upload_slots)

        create(:post, uploader: @user, created_at: 2.hours.ago)
        assert_equal(15, @user.upload_limit.upload_slots)
      end
    end

    context "maxed?" do
      should "be true once the user has enough points for the highest level" do
        points_to_max = UploadLimit.level_to_points(UploadLimit.points_to_level(UploadLimit::MAXIMUM_POINTS))

        create(:post, uploader: @user, created_at: 10.days.ago)
        @user.update!(upload_points: points_to_max)
        assert(@user.upload_limit.maxed?)
        @user.update!(upload_points: points_to_max - 1)
        assert_not(@user.upload_limit.maxed?)
      end
    end
  end
end
