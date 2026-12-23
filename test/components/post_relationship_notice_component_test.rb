require "test_helper"

class PostRelationshipNoticeComponentTest < ViewComponent::TestCase
  def render_notice(post, parent:, children:, cookies: {})
    render_inline(PostRelationshipNoticeComponent.new(post: post, parent: parent, children: children, current_user: User.anonymous, cookies: cookies))
  end

  context "The PostRelationshipNoticeComponent" do
    setup do
      @parent = create(:post)
      @post = create(:post, parent: @parent)
      @sibling = create(:post, parent: @parent)
    end

    should "show the number of children on a parent post" do
      render_notice(@parent, parent: @parent, children: [@post, @sibling])

      assert_css(".post-notice-parent", text: /This post has 2 children/)
      assert_css(".post-preview", count: 3)
      assert_css(".current-post", count: 1)
      assert_css(".current-post[data-id='#{@parent.id}']")
    end

    should "show the parent and the number of siblings on a child post" do
      render_notice(@post, parent: @parent, children: [@post, @sibling])

      assert_css(".post-notice-child", text: /This post belongs to a parent\s+and has 1 sibling/)
      assert_css(".post-preview", count: 3)
      assert_css(".current-post", count: 1)
      assert_css(".current-post[data-id='#{@post.id}']")
    end

    should "not mention siblings on an only child" do
      render_notice(@post, parent: @parent, children: [@post])

      assert_css(".post-notice-child", text: /belongs to a parent/)
      assert_no_text("sibling")
    end

    should "hide the previews if the user hid them before" do
      render_notice(@post, parent: @parent, children: [@post], cookies: { "show-relationship-previews" => "0" })

      assert_css(".post-relationship-previews.hidden")
      assert_css(".post-relationship-toggle span:not(.hidden)", text: "show »", count: 1)
    end
  end
end
