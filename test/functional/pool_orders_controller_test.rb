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
