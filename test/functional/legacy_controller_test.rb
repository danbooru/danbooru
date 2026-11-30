require "test_helper"

class LegacyControllerTest < ActionDispatch::IntegrationTest
  context "The legacy controller" do
    context "post action" do
      should "work" do
        get "/post/index.xml"
        assert_response :success

        get "/post/index.json"
        assert_response :success
      end
    end

    context "tag action" do
      should "work" do
        get "/tag/index.xml"
        assert_response :success

        get "/tag/index.json"
        assert_response :success
      end
    end

    context "/forum/show/:id" do
      should "redirect to the forum post" do
        get "/forum/show/123"
        assert_redirected_to "/forum_posts/123?page="
      end

      should "escape the ID and page" do
        get "/forum/show/a%20b%5B%C3%A9", params: { page: "a b" }
        assert_redirected_to "/forum_posts/a%20b%5B%C3%A9?page=a+b"
      end
    end
  end
end
