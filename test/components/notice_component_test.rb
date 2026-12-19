require "test_helper"

class NoticeComponentTest < ViewComponent::TestCase
  context "The NoticeComponent" do
    should "render the notice message" do
      render_inline(NoticeComponent.new("hello world"))

      assert_css("#notice")
      assert_css("#notice .prose", text: "hello world")
      assert_css("#notice[data-type=info][data-autoclose=false]")
    end

    should "render an error notice that closes by itself" do
      render_inline(NoticeComponent.new("hello world", type: :error, autoclose: true))

      assert_css("#notice[data-type=error][data-autoclose=true] .prose", text: "hello world")
    end
  end
end
