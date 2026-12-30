require "test_helper"

class PoolOrdersControllerTest < ActionDispatch::IntegrationTest
  context "The pool orders controller" do
    context "edit action" do
      should "render" do
        user = create(:user)

        as(user) do
          posts = create_list(:post, 3)
          pool = create(:pool)
          posts.each { |p| pool.add!(p) }

          get_auth edit_pool_order_path(pool), user
          assert_response :success
          assert_select "article.post-preview", 3
        end
      end

      should "keep posts the user can't see in the list" do
        user = create(:user)
        visible_post = create(:post)
        banned_post = create(:post, is_banned: true)
        pool = as(user) { create(:pool, post_ids: [visible_post.id, banned_post.id]) }

        get_auth edit_pool_order_path(pool), user
        assert_response :success
        assert_select "#sortable li", count: 2
        assert_select "#sortable li[id='pool[post_ids]_#{visible_post.id}'] article.post-preview", count: 1
        assert_select "#sortable li[id='pool[post_ids]_#{banned_post.id}']", text: "Hidden: Post ##{banned_post.id}"
      end

      should "show a text box instead of thumbnails for a large pool" do
        user = create(:user)
        pool = as(user) { create(:pool, post_ids: create_list(:post, 2).pluck(:id)) }

        stub_const(Pool, :POOL_ORDER_LIMIT, 1) do
          get_auth edit_pool_order_path(pool), user
          assert_response :success
          assert_select "#sortable", count: 0
          assert_select "textarea[name='pool[post_ids_string]']", text: pool.post_ids.join(" ")
        end
      end
    end
  end
end
