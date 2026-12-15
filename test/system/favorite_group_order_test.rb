require "application_system_test_case"

class FavoriteGroupOrderTest < ApplicationSystemTestCase
  run_in :chromium, :firefox, :webkit

  context "The favorite group order page" do
    should "save the new order after dragging a post" do
      user = create(:user)
      posts = create_list(:post, 3)
      favorite_group = create(:favorite_group, creator: user, post_ids: posts.map(&:id))
      fast_signin user
      visit edit_favorite_group_order_path(favorite_group)
      find("#sortable li:last-child").drag_to(find("#sortable li:first-child"))
      page.driver.with_playwright_page { |playwright_page| playwright_page.expect_navigation { click_button "Update" } }

      assert_equal([posts[0].id, posts[2].id, posts[1].id], favorite_group.reload.post_ids)
    end

    should "save the order from the text box when the favgroup has too many posts to reorder by dragging" do
      user = create(:gold_user)
      posts = create_list(:post, 2)
      favgroup = create(:favorite_group, creator: user, post_ids: posts.map(&:id))
      fast_signin user

      stub_const(FavoriteGroup, :ORDER_LIMIT, 1) do
        visit edit_favorite_group_order_path(favgroup)
        fill_in "Posts", with: "#{posts[1].id} #{posts[0].id}"
        page.execute_script("document.body.dataset.unsaved = 'true'")
        click_button "Update"
        assert_no_selector "body[data-unsaved]"
      end

      assert_equal [posts[1].id, posts[0].id], favgroup.reload.post_ids
    end

    should "show an error and keep the typed order when saving fails" do
      user = create(:user)
      posts = create_list(:post, 3)
      favgroup = create(:favorite_group, creator: user, post_ids: posts.map(&:id))
      typed_order = "#{posts[2].id} #{posts[0].id} #{posts[1].id} 0"

      stub_const(FavoriteGroup, :ORDER_LIMIT, 2) do
        fast_signin user
        visit edit_favorite_group_order_path(favgroup)
        fill_in "Posts", with: typed_order
        click_button "Update"

        assert_notice("Cannot add invalid post(s) to favgroup: 0")
        assert_field "Posts", with: typed_order
        assert_equal(posts.map(&:id), favgroup.reload.post_ids)
      end
    end
  end
end
