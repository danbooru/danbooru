require "test_helper"

class DeletedPostButtonsComponentTest < ViewComponent::TestCase
  def render_buttons(post, current_user:)
    render_inline(DeletedPostButtonsComponent.new(post: Post.find(post.id), current_user: current_user))
  end

  context "The DeletedPostButtonsComponent" do
    setup do
      @user = create(:user)
      @approver = create(:approver)
      @post = create(:deleted_post)
    end

    should "only show the appeal button to members" do
      render_buttons(@post, current_user: @user)

      assert_css("a[data-dialog=appeal][href='/post_appeals/new?post_appeal%5Bpost_id%5D=#{@post.id}']:not([disabled])", text: "Appeal")
      assert_no_text("Undelete")
    end

    should "show the appeal and undelete buttons to approvers" do
      render_buttons(@post, current_user: @approver)

      assert_no_css("span[title]")
      assert_css("a:not([disabled])", text: "Appeal")
      assert_css("a[data-method=post][href='/post_approvals?post_id=#{@post.id}']:not([disabled])", text: "Undelete")
    end

    should "have a keyboard shortcut and a confirmation for the undelete button" do
      render_buttons(@post, current_user: @approver)

      assert_css("a[data-shortcut='shift+o'][data-shortcut-when=':not([disabled])'][data-confirm='Are you sure you want to undelete this post?']", text: "Undelete", count: 1)
    end

    should "not show any buttons to anonymous or banned users" do
      render_buttons(@post, current_user: User.anonymous)
      assert_no_css("a")

      render_buttons(@post, current_user: create(:banned_user))
      assert_no_css("a")

      render_buttons(@post, current_user: create(:banned_user, level: User::Levels::APPROVER))
      assert_no_css("a")
    end

    should "not show the appeal button if the user can't see the post" do
      render_buttons(create(:deleted_post, is_banned: true), current_user: @user)

      assert_no_css("a")
    end

    should "disable the appeal button if the user already appealed the post" do
      create(:post_appeal, post: @post, creator: @user, status: :rejected)
      @post.update!(is_deleted: true)

      render_buttons(@post, current_user: @user)
      assert_css("span[title='You already appealed this post'] a[disabled]", text: "Appeal")

      render_buttons(@post, current_user: create(:user))
      assert_css("a:not([disabled])", text: "Appeal")
    end

    should "disable the undelete button if the user uploaded the post, unless they're an admin" do
      admin = create(:admin_user)

      render_buttons(create(:deleted_post, uploader: @approver), current_user: @approver)
      assert_css("span[title=\"You can't undelete your own upload\"] a[disabled]", text: "Undelete")

      render_buttons(create(:deleted_post, uploader: admin), current_user: admin)
      assert_css("a:not([disabled])", text: "Undelete")
    end

    should "disable the undelete button if the user already approved the post, unless they're an admin" do
      admin = create(:admin_user)
      create(:post_approval, post: @post, user: @approver)
      @post.reload.update!(is_deleted: true)
      create(:post_approval, post: @post, user: admin)
      @post.reload.update!(is_deleted: true)

      render_buttons(@post, current_user: @approver)
      assert_css("span[title='You already approved this post before'] a[disabled]", text: "Undelete")

      render_buttons(@post, current_user: admin)
      assert_css("a:not([disabled])", text: "Undelete")
    end
  end
end
