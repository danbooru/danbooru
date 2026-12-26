require "test_helper"

class PostApprovalButtonsComponentTest < ViewComponent::TestCase
  def render_approval_buttons(post, current_user:, **options)
    render_inline(PostApprovalButtonsComponent.new(post: post, current_user: current_user, **options))
  end

  context "The PostApprovalButtonsComponent" do
    setup do
      @approver = create(:approver)
      @post = create(:post, is_pending: true)
    end

    should "show the approve, skip, and reject buttons" do
      render_approval_buttons(@post, current_user: @approver)

      assert_css("a[data-method=post][href='/post_approvals?post_id=#{@post.id}']:not([disabled])", text: "Approve")
      assert_css("a[data-method=post][href*='reason%5D=disinterest']:not([disabled])", text: "Skip")
      assert_css("a[data-method=post][href*='reason%5D=poor_quality']", text: "Poor quality", visible: :all)
      assert_css("a[data-method=post][href*='reason%5D=breaks_rules']", text: "Breaks rules", visible: :all)
    end

    should "disable the approve button if the user uploaded the post, unless they're an admin" do
      admin = create(:admin_user)

      render_approval_buttons(create(:pending_post, uploader: @approver), current_user: @approver)
      assert_css("a[disabled]", text: "Approve")

      render_approval_buttons(create(:pending_post, uploader: admin), current_user: admin)
      assert_css("a:not([disabled])", text: "Approve")
    end

    should "only have a keyboard shortcut for the approve button if enabled" do
      render_approval_buttons(@post, current_user: @approver, shortcut: true)
      assert_css("a[data-shortcut='shift+o'][data-shortcut-when=':not([disabled])']", text: "Approve", count: 1)

      render_approval_buttons(@post, current_user: @approver)
      assert_no_css("a[data-shortcut]")
    end

    should "disable the approve button for everyone who already approved the post, not only the latest approver" do
      other_approver = create(:approver)
      create(:post_approval, post: @post, user: @approver)
      create(:post_flag, post: @post.reload)
      create(:post_approval, post: @post.reload, user: other_approver)
      @post.reload.update!(is_flagged: true)

      render_approval_buttons(@post.reload, current_user: @approver)
      assert_css("a[disabled]", text: "Approve")

      render_approval_buttons(@post.reload, current_user: other_approver)
      assert_css("a[disabled]", text: "Approve")

      render_approval_buttons(@post.reload, current_user: create(:approver))
      assert_css("a:not([disabled])", text: "Approve")
    end

    should "disable the skip button and edit the existing rejection if the user already disapproved the post" do
      create(:post_disapproval, post: @post)
      disapproval = create(:post_disapproval, post: @post, user: @approver)
      render_approval_buttons(@post.reload, current_user: @approver)

      assert_css("a[disabled]", text: "Skip")
      assert_css("a[data-dialog=rejection][href='/post_disapprovals/#{disapproval.id}/edit']", text: "Detailed Rejection", visible: :all)
    end
  end
end
