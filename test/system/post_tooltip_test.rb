require "application_system_test_case"

class PostTooltipSystemTest < ApplicationSystemTestCase
  run_in :chromium, :firefox, :webkit

  context "Post tooltips" do
    setup do
      @post = create(:post, file_ext: "swf")
    end

    context "on a post thumbnail" do
      should "show the tooltip when hovering over the thumbnail" do
        visit posts_path

        find(".post-preview img").hover
        assert_selector ".post-tooltip-body"
      end

      should "hide the tooltip with escape" do
        visit posts_path

        find(".post-preview img").hover
        assert_selector ".post-tooltip-body"

        send_global_key("Escape")
        assert_no_selector ".post-tooltip-body"
      end

      should "show an error if the tooltip fails to load" do
        visit posts_path
        stub_browser_request("**/posts/#{@post.id}?variant=tooltip*", status: 500, contentType: "text/html", body: "Server error")

        find(".post-preview img").hover
        assert_notice "Error displaying tooltip (HTTP error 500)"
      end
    end

    context "on a post #xxx link" do
      should "show the tooltip when hovering over the link" do
        user = create(:user, created_at: 1.month.ago)
        comment = as(user) { create(:comment, post: @post, body: "post ##{@post.id}") }

        visit comment_path(comment)
        find(".dtext-post-id-link").hover
        assert_selector ".post-tooltip-body"
      end
    end
  end
end
