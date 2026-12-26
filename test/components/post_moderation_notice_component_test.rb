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
  end
end
