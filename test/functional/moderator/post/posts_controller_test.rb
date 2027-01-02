require "test_helper"

module Moderator
  module Post
    class PostsControllerTest < ActionDispatch::IntegrationTest
      context "The moderator posts controller" do
        setup do
          @admin = create(:admin_user)
          travel_to(1.month.ago) do
            @user = create(:gold_user)
          end

          as(@user) do
            @post = create(:post_with_file)
          end
        end

        context "expunge action" do
          should "expunge the post in a background job" do
            post_auth expunge_moderator_post_post_path(@post), @admin, params: { format: "js" }

            assert_response :success
            assert_enqueued_jobs(1, only: ExpungePostJob)
            assert_equal(true, ::Post.exists?(@post.id))
          end

          should "respond successfully to API requests" do
            post_auth expunge_moderator_post_post_path(@post), @admin, params: { format: "json" }

            assert_response :success
            assert_enqueued_jobs(1, only: ExpungePostJob)
          end

          should "expunge the post once the job runs" do
            post_auth expunge_moderator_post_post_path(@post), @admin, params: { format: "js" }
            perform_enqueued_jobs

            assert_equal(false, ::Post.exists?(@post.id))
          end

          should "be rate limited" do
            freeze_time
            Danbooru.config.stubs(:rate_limits_enabled?).returns(true)
            login_as(@admin)

            10.times do
              post expunge_moderator_post_post_path(@post), xhr: true
              assert_response :success
            end

            post expunge_moderator_post_post_path(@post), xhr: true
            assert_response 429
          end
        end

        context "ban action" do
          should "ban the post" do
            post_auth ban_moderator_post_post_path(@post), @admin

            assert_redirected_to @post
            assert_equal(true, @post.reload.is_banned?)
          end

          should "not allow banned approvers to ban posts" do
            @banned_approver = create(:banned_user, level: User::Levels::APPROVER)
            post_auth ban_moderator_post_post_path(@post), @banned_approver

            assert_response 403
            assert_equal(false, @post.reload.is_banned?)
          end

          should "not allow members to ban posts" do
            post_auth ban_moderator_post_post_path(@post), create(:user)

            assert_response 403
            assert_equal(false, @post.reload.is_banned?)
          end
        end

        context "unban action" do
          should "unban the post" do
            @post.ban!(@admin)
            post_auth unban_moderator_post_post_path(@post), @admin

            assert_redirected_to(@post)
            assert_equal(false, @post.reload.is_banned?)
          end

          should "not allow banned approvers to unban posts" do
            @post.update!(is_banned: true)
            @banned_approver = create(:banned_user, level: User::Levels::APPROVER)
            post_auth unban_moderator_post_post_path(@post), @banned_approver

            assert_response 403
            assert_equal(true, @post.reload.is_banned?)
          end

          should "not allow members to unban posts" do
            @post.update!(is_banned: true)
            post_auth unban_moderator_post_post_path(@post), create(:user)

            assert_response 403
            assert_equal(true, @post.reload.is_banned?)
          end
        end
      end
    end
  end
end
