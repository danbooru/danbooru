require "test_helper"

class RateLimitsControllerTest < ActionDispatch::IntegrationTest
  context "The rate limits controller" do
    context "index action" do
      setup do
        @user = create(:user)
        create(:rate_limit, key: @user.cache_key)
      end

      should "show all rate limits to a superadmin" do
        get_auth rate_limits_path, create(:superadmin_user)

        assert_response :success
        assert_select "tbody tr", count: 2 # 1 for @user, plus 1 for the IP the login comes from (the login has no session cookie, so it doesn't get a session limit)
      end

      should "show the user their own rate limits" do
        get_auth rate_limits_path, @user

        assert_response :success
        assert_select "tbody tr", count: 1 # @user's rate limit
      end

      should "not show users rate limits belonging to other users" do
        get_auth rate_limits_path, create(:user)

        assert_response :success
        assert_select "tbody tr", count: 0
      end

      should "render humanized action names and status pills" do
        create(:rate_limit, action: "posts:create", key: @user.cache_key, points: 40)
        create(:rate_limit, action: "notes:write:post-1", key: @user.cache_key, points: -1, limited: true)

        get_auth rate_limits_path, @user

        assert_response :success
        assert_select "td", text: /Posts: create/
        assert_select "td", text: /Notes: write/
        assert_select ".chip-green", text: "OK"
        assert_select ".chip-red", text: "Limited"
      end

      should "collapse rows that share the same key and humanized action into the most limited one" do
        create(:rate_limit, action: "notes:write:post-1", key: @user.cache_key, points: 10)
        create(:rate_limit, action: "notes:write:post-2", key: @user.cache_key, points: -1, limited: true)

        get_auth rate_limits_path, @user

        assert_response :success
        assert_select "td", text: /Notes: write/, count: 1
        assert_select ".chip-red", text: "Limited"
      end

      should "not collapse rows that share the same humanized action but belong to different keys" do
        create(:rate_limit, action: "test", key: SecureRandom.hex)

        get_auth rate_limits_path, create(:owner_user)

        assert_select "td", text: /Test/, count: 2
      end
    end
  end
end
