require "test_helper"

class PostApprovalButtonsComponentTest < ViewComponent::TestCase
  def render_approval_buttons(post, current_user:)
    render_inline(PostApprovalButtonsComponent.new(post: post, current_user: current_user))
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

    should "disable the approve button if the user can't approve the post" do
      post = create(:post, is_pending: true, uploader: @approver)
      render_approval_buttons(post, current_user: @approver)

      assert_css("a[disabled]", text: "Approve")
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
