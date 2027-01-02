require "test_helper"

class PostModerationNoticeComponentTest < ViewComponent::TestCase
  def render_notice(post, current_user: User.anonymous)
    as(current_user) do
      render_inline(PostModerationNoticeComponent.new(post: post.reload, current_user: current_user))
    end
  end

  context "The PostModerationNoticeComponent" do
    should "show nothing on an active post" do
      render_notice(create(:post))

      assert_no_css(".post-notice")
    end

    should "show both the banned and deleted notices on a banned and deleted post" do
      render_notice(create(:post, is_banned: true, is_deleted: true))

      assert_css(".post-notice-banned", text: /takedown request/)
      assert_css(".post-notice-deleted", text: /This post was deleted/)
    end

    should "show the flag reason on a flagged post" do
      flag = create(:post_flag, reason: "bad anatomy")
      render_notice(flag.post)

      assert_css(".post-notice-pending", text: /This post was flagged and is pending approval/)
      assert_css(".post-flag-reason", text: /bad anatomy/)
    end

    should "show the flagger to moderators" do
      flag = create(:post_flag)
      render_notice(flag.post, current_user: create(:moderator_user))

      assert_css(".post-flag-reason a[data-user-id='#{flag.creator_id}']")
    end

    should "not show the flagger to approvers" do
      flag = create(:post_flag)
      render_notice(flag.post, current_user: create(:approver))

      assert_css(".post-flag-reason", text: /xxx/)
      assert_no_css(".post-flag-reason a[data-user-id]")
    end

    should "show the appeal reason on an appealed post" do
      appeal = create(:post_appeal, reason: "looks fine")
      render_notice(appeal.post)

      assert_css(".post-notice-pending", text: /This post was appealed and is pending approval/)
      assert_css(".post-appeal-reason", text: /looks fine/)
    end

    should "show the deletion reason on a deleted post" do
      post = create(:post)
      post.delete!("bad anatomy", user: create(:approver))
      render_notice(post)

      assert_css(".post-notice-deleted", text: /deleted for the following reason/)
      assert_css(".post-flag-reason", text: /bad anatomy/)
    end

    should "only show the upload feedback advice to the uploader of a deleted post" do
      post = create(:post, is_deleted: true)

      render_notice(post, current_user: post.uploader)
      assert_css(".post-notice-deleted", text: /Upload Feedback Thread/)

      render_notice(post, current_user: create(:user))
      assert_no_text("Upload Feedback Thread")
    end

    should "only show the disapprovals to approvers during the moderation period" do
      post = create(:pending_post)
      create(:post_disapproval, post: post, message: "bad [b]anatomy[/b]")
      create(:post_disapproval, post: post, message: "blurry & <dark>")

      render_notice(post, current_user: create(:approver))
      assert_css(".post-notice-pending p", text: /reviewed by 2 approvers/)
      assert_css(".post-notice-pending .prose", text: '"bad anatomy" and "blurry & <dark>".')
      assert_css(".post-notice-pending .prose strong", text: "anatomy")

      render_notice(post, current_user: create(:user))
      assert_no_text("reviewed by")
    end

    should "show the disapprovals to everyone after the moderation period" do
      post = create(:pending_post, created_at: (Danbooru.config.moderation_period + 1.day).ago)
      create(:post_disapproval, post: post)
      render_notice(post)

      assert_css(".post-notice-pending p", text: /reviewed by 1 approver\./)
    end

    should "show the disapprovals but not the approval buttons on a deleted post" do
      post = create(:pending_post)
      create(:post_disapproval, post: post, message: "blurry")
      post.delete!("bad anatomy", user: create(:approver))
      render_notice(post, current_user: create(:approver))

      assert_css(".post-notice-deleted p", text: /reviewed by 1 approver\..*Messages:\s+"blurry"\./m)
      assert_no_css("a", text: "Approve")
    end

    context "on a deleted post" do
      setup do
        @user = create(:user)
        @approver = create(:approver)
        @post = create(:deleted_post)
      end

      should "only show the appeal button to members" do
        render_notice(@post, current_user: @user)

        assert_css("a[data-dialog=appeal][href='/post_appeals/new?post_appeal%5Bpost_id%5D=#{@post.id}']:not([disabled])", text: "Appeal")
        assert_no_text("Undelete")
      end

      should "show the appeal and undelete buttons to approvers" do
        render_notice(@post, current_user: @approver)

        assert_no_css(".post-notice-deleted span[title]")
        assert_css("a:not([disabled])", text: "Appeal")
        assert_css("a[data-method=post][href='/post_approvals?post_id=#{@post.id}']:not([disabled])", text: "Undelete")
      end

      should "have a keyboard shortcut and a confirmation for the undelete button" do
        render_notice(@post, current_user: @approver)

        assert_css("a[data-shortcut='shift+o'][data-shortcut-when=':not([disabled])'][data-confirm='Are you sure you want to undelete this post?']", text: "Undelete", count: 1)
      end

      should "not show any buttons to anonymous or banned users" do
        render_notice(@post, current_user: User.anonymous)
        assert_no_css("a", text: /Appeal|Undelete/)

        render_notice(@post, current_user: create(:banned_user))
        assert_no_css("a", text: /Appeal|Undelete/)

        render_notice(@post, current_user: create(:banned_user, level: User::Levels::APPROVER))
        assert_no_css("a", text: /Appeal|Undelete/)
      end

      should "not show the appeal button if the user can't see the post" do
        render_notice(create(:deleted_post, is_banned: true), current_user: @user)

        assert_no_css("a", text: /Appeal|Undelete/)
      end

      should "disable the appeal button if the user already appealed the post" do
        create(:post_appeal, post: @post, creator: @user, status: :rejected)
        @post.update!(is_deleted: true)

        render_notice(@post, current_user: @user)
        assert_css("span[title='You already appealed this post'] a[disabled]", text: "Appeal")

        render_notice(@post, current_user: create(:user))
        assert_css("a:not([disabled])", text: "Appeal")
      end

      should "disable the undelete button if the user uploaded the post, unless they're an admin" do
        admin = create(:admin_user)

        render_notice(create(:deleted_post, uploader: @approver), current_user: @approver)
        assert_css("span[title=\"You can't undelete your own upload\"] a[disabled]", text: "Undelete")

        render_notice(create(:deleted_post, uploader: admin), current_user: admin)
        assert_css("a:not([disabled])", text: "Undelete")
      end

      should "disable the undelete button if the user already approved the post, unless they're an admin" do
        admin = create(:admin_user)
        create(:post_approval, post: @post, user: @approver)
        @post.reload.update!(is_deleted: true)
        create(:post_approval, post: @post, user: admin)
        @post.reload.update!(is_deleted: true)

        render_notice(@post, current_user: @approver)
        assert_css("span[title='You already approved this post before'] a[disabled]", text: "Undelete")

        render_notice(@post, current_user: admin)
        assert_css("a:not([disabled])", text: "Undelete")
      end
    end
  end
end
