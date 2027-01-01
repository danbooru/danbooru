require "test_helper"

class PoolElementsControllerTest < ActionDispatch::IntegrationTest
  context "The pools posts controller" do
    setup do
      @user = travel_to(1.month.ago) { create(:user) }
      @mod = create(:moderator_user)
      as(@user) do
        @post = create(:post)
        @pool = create(:pool, name: "abc")
      end
    end

    context "new action" do
      should "render for html and js" do
        get_auth new_pool_element_path(post_id: @post.id), @user
        assert_response :success
        assert_select "form[action=?]", pool_element_path do
          assert_select "input[type=hidden][name=post_id][value=?]", @post.id.to_s
          assert_select "input[name=pool_name]"
          assert_select "input.button-primary[type=submit][value=Add]"
        end

        get_auth new_pool_element_path(post_id: @post.id), @user, xhr: true, as: :js
        assert_response :success
        assert_includes response.body, "Danbooru.Dialog.open("
      end

      should "not allow anonymous or banned users" do
        get new_pool_element_path(post_id: @post.id)
        assert_response 403

        get_auth new_pool_element_path(post_id: @post.id), create(:banned_user)
        assert_response 403
      end

      should "not serialize the post for json requests" do
        get_auth new_pool_element_path(post_id: @post.id), @user, as: :json
        assert_response 406
      end
    end

    context "create action" do
      should "return 400 for a post_id param that isn't a string or integer" do
        post_auth pool_element_path, @user, params: { pool_id: @pool.id, post_id: [@post.id] }, as: :json
        assert_response 400
        assert_equal([], @pool.reload.post_ids)
      end

      should "return 400 for a pool_name param that isn't a string" do
        post_auth pool_element_path, @user, params: { pool_name: [@pool.name], post_id: @post.id }, as: :json
        assert_response 400
      end

      should "add a post to a pool" do
        post_auth pool_element_path, @user, params: { pool_id: @pool.id, post_id: @post.id, format: "json" }
        assert_response :success
        assert_equal([@post.id], @pool.reload.post_ids)
      end

      should "work with only=" do
        post_auth pool_element_path, @user, params: { pool_id: @pool.id, post_id: @post.id, only: "id,name", format: "json" }
        assert_response :success
        assert_equal({ "id" => @pool.id, "name" => "abc" }, response.parsed_body)
      end

      should "add a post to a pool once and only once" do
        as(@user) { @pool.add!(@post) }
        post_auth pool_element_path, @user, params: { pool_id: @pool.id, post_id: @post.id, format: "json" }
        assert_response :success
        assert_equal([@post.id], @pool.reload.post_ids)
      end

      should "not allow banned users to add a post to a pool" do
        post_auth pool_element_path, create(:banned_user), params: { pool_id: @pool.id, post_id: @post.id, format: "json" }
        assert_response 403
        assert_equal([], @pool.reload.post_ids)
      end

      should "show an error when the pool is full" do
        pool = build(:pool, post_ids: ((@post.id + 1)..(@post.id + Pool::MAX_POST_COUNT)).to_a)
        as(@user) { pool.save!(validate: false) }
        post_auth pool_element_path(format: "js"), @user, params: { pool_name: pool.name, post_id: @post.id }

        assert_js_notice(:error, "Post ids can't have more than 25000 posts")

        post_auth pool_element_path, @user, params: { pool_name: pool.name, post_id: @post.id }
        assert_response :success
        assert_equal("Post ids can't have more than 25000 posts", flash[:notice])
        assert_select "input[name=pool_name][value=?]", pool.name

        assert_not_includes(pool.reload.post_ids, @post.id)
      end

      should "return an error when adding a post to a deleted pool" do
        as(@mod) { @pool.update!(is_deleted: true) }

        post_auth pool_element_path, @user, params: { pool_id: @pool.id, post_id: @post.id, format: "json" }
        assert_response 422
        assert_equal(["You can't add posts to a deleted pool"], response.parsed_body.dig("errors", "base"))

        post_auth pool_element_path, @user, params: { pool_id: @pool.id, post_id: @post.id, format: "js" }
        assert_js_notice(:error, "You can't add posts to a deleted pool")

        post_auth pool_element_path, @user, params: { pool_id: @pool.id, post_id: @post.id }
        assert_response :success
        assert_equal("You can't add posts to a deleted pool", flash[:notice])
        assert_select "input[name=post_id][value=?]", @post.id.to_s

        assert_equal([], @pool.reload.post_ids)
      end
    end
  end
end
