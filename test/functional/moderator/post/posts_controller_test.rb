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

        context "confirm_move_favorites action" do
          should "render" do
            get_auth confirm_move_favorites_moderator_post_post_path(@post), @admin

            assert_response :success
            assert_select "form[action='#{move_favorites_moderator_post_post_path(@post)}'] input[value=Submit]"
          end
        end

        context "move_favorites action" do
          setup do
            @admin = create(:admin_user)
          end

          should "move the favorites to the parent post" do
            as(@user) do
              @parent = create(:post)
              @child = create(:post, parent: @parent)
            end
            users = create_list(:user, 2)
            users.each do |u|
              Favorite.create!(post: @child, user: u)
              @child.reload
            end

            post_auth move_favorites_moderator_post_post_path(@child.id), @admin, params: { commit: "Submit" }
            assert_redirected_to(@child)
            @parent.reload
            @child.reload
            as(@admin) do
              assert_equal(users.map(&:id).sort, @parent.favorites.map(&:user_id).sort)
              assert_equal([], @child.favorites.map(&:user_id))
            end
          end

          should_when_fixed "keep the order of each user's favorites (#2936)" do
            parent = as(@user) { create(:post) }
            child = as(@user) { create(:post, parent: parent) }
            other_post = as(@user) { create(:post) }
            create(:favorite, post: child, user: @user)
            create(:favorite, post: other_post, user: @user)

            post_auth move_favorites_moderator_post_post_path(child), @admin, params: { commit: "Submit" }

            assert_equal([other_post.id, parent.id], @user.favorites.order(id: :desc).pluck(:post_id))
          end

          should "not allow banned approvers to move favorites" do
            as(@user) do
              @parent = create(:post)
              @child = create(:post, parent: @parent)
            end
            users = create_list(:user, 2)
            users.each { |u| Favorite.create!(post: @child, user: u) }

            @banned_approver = create(:banned_user, level: User::Levels::APPROVER)
            post_auth move_favorites_moderator_post_post_path(@child.id), @banned_approver, params: { commit: "Submit" }

            assert_response 403
            assert_equal([], @parent.reload.favorites.to_a)
          end

          should "not move the favorites of a post without a parent" do
            create(:favorite, post: @post)

            post_auth move_favorites_moderator_post_post_path(@post), @admin, params: { commit: "Submit" }

            assert_response 403
            assert_equal(1, @post.reload.favorites.count)
          end

          should "not allow members to move favorites" do
            as(@user) do
              @parent = create(:post)
              @child = create(:post, parent: @parent)
            end
            create(:favorite, post: @child)

            post_auth move_favorites_moderator_post_post_path(@child.id), create(:user), params: { commit: "Submit" }

            assert_response 403
            assert_equal(0, @parent.reload.favorites.count)
            assert_equal(1, @child.reload.favorites.count)
          end
        end

        context "expunge action" do
          should "expunge the post in a background job" do
            post_auth expunge_moderator_post_post_path(@post), @admin, params: { format: "js" }

            assert_response :success
            assert_enqueued_jobs(1, only: ExpungePostJob)
            assert_equal(true, ::Post.exists?(@post.id))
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
