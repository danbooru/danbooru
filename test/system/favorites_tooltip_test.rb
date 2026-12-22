require "application_system_test_case"

class FavoritesTooltipSystemTest < ApplicationSystemTestCase
  run_in :chromium, :firefox, :webkit

  context "The favorites tooltip" do
    should "show the post's favorites, reloaded each time the tooltip is shown" do
      post = create(:post)
      create(:favorite, post: post, user: create(:user, name: "firstfan"))

      visit post_path(post)
      find(".post-favcount a").hover
      assert_selector ".favorites-tooltip", text: "firstfan"

      create(:favorite, post: post, user: create(:user, name: "secondfan"))
      find("#post-info-status").hover
      assert_no_selector ".favorites-tooltip"

      find(".post-favcount a").hover
      assert_selector ".favorites-tooltip", text: "secondfan"
    end
  end
end
