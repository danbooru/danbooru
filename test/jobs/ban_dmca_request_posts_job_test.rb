require "test_helper"

class BanDmcaRequestPostsJobTest < ActiveJob::TestCase
  context "BanDmcaRequestPostsJob" do
    setup do
      @superadmin = create(:superadmin_user)
      @post = create(:post)
      @banned_post = create(:post, is_banned: true)
      @dmca_request = create(:dmca_request, infringing_urls: "#{Routes.post_url(@post)}\n#{Routes.post_url(@banned_post)}")
    end

    should "ban the request's unbanned posts as the given user" do
      assert_difference("ModAction.post_ban.count", 1) do
        BanDmcaRequestPostsJob.perform_now(@dmca_request, @superadmin)
      end

      assert_equal(true, @post.reload.is_banned?)
      assert_equal(@superadmin, ModAction.post_ban.last.creator)
      assert_equal(@post, ModAction.post_ban.last.subject)
    end

    should "not ban the posts if the request was rejected" do
      @dmca_request.update!(status: :rejected, updater: @superadmin)

      assert_no_difference("ModAction.post_ban.count") do
        BanDmcaRequestPostsJob.perform_now(@dmca_request, @superadmin)
      end

      assert_equal(false, @post.reload.is_banned?)
    end

    should "retry when banning a post fails" do
      Post.any_instance.stubs(:ban!).raises(ActiveRecord::ConnectionFailed)

      BanDmcaRequestPostsJob.perform_later(@dmca_request, @superadmin)
      perform_enqueued_jobs

      assert_enqueued_jobs 1, only: BanDmcaRequestPostsJob
    end
  end
end
