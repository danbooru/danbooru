require "test_helper"

class FavoriteGroupsControllerTest < ActionDispatch::IntegrationTest
  context "The favorite groups controller" do
    setup do
      @user = create(:gold_user)
      @favgroup = create(:favorite_group, creator: @user)
      @private_favgroup = create(:private_favorite_group, creator: @user)
    end

    context "index action" do
      setup do
        @mod_favgroup = create(:favorite_group, name: "Beautiful Smile", creator: build(:moderator_user))
      end

      should "only list public favgroups for anonymous users" do
        get favorite_groups_path

        assert_response :success
        assert_select "a[href='#{favorite_group_path(@favgroup)}']", text: @favgroup.pretty_name
        assert_select "a[href='#{favorite_group_path(@private_favgroup)}']", count: 0
      end

      should "only show the edit and delete links on the user's own favgroups" do
        get_auth favorite_groups_path, @user

        assert_response :success
        assert_select "a[href='#{edit_favorite_group_path(@favgroup)}']", text: "Edit"
        assert_select "a[data-method=delete][href='#{favorite_group_path(@favgroup)}']", text: "Delete"
        assert_select "a[href='#{edit_favorite_group_path(@mod_favgroup)}']", count: 0
        assert_select "a[data-method=delete][href='#{favorite_group_path(@mod_favgroup)}']", count: 0
      end

      should "link to the last page of favgroups with more than one page" do
        @user.update!(per_page: 2)
        @favgroup.update!(post_ids: create_list(:post, 3).pluck(:id))

        get_auth favorite_groups_path, @user
        assert_response :success
        assert_select "a.last-page", count: 1
        assert_select "a.last-page[href='#{favorite_group_path(@favgroup, page: 2)}']", text: "page 2"
      end

      should respond_to_search.with { [@mod_favgroup, @favgroup] }
      should respond_to_search(name_contains: "eautiful").with { @mod_favgroup }
      should respond_to_search(name_contains: "beautiful smile").with { @mod_favgroup }
      should respond_to_search(name_contains: "smiling beauty").with { [] }
      should respond_to_search(name_matches: "eautiful").with { [] }

      should "only show private favgroups to their creator and superadmins" do
        get_auth favorite_groups_path, create(:admin_user), as: :json
        assert_equal([@mod_favgroup.id, @favgroup.id], response.parsed_body.pluck("id"))

        get_auth favorite_groups_path, @user, as: :json
        assert_equal([@mod_favgroup.id, @private_favgroup.id, @favgroup.id], response.parsed_body.pluck("id"))

        get_auth favorite_groups_path, create(:superadmin_user), as: :json
        assert_equal([@mod_favgroup.id, @private_favgroup.id, @favgroup.id], response.parsed_body.pluck("id"))
      end

      should "return 422 for post IDs that aren't integers" do
        get favorite_groups_path, params: { search: { post_ids_include_any_array: ["x"] }}, as: :json
        assert_response 422
        assert_equal("post_ids_include_any_array must be a list of integers", response.parsed_body["message"])
      end

      should "only list the user's favgroups on /users/:id/favorite_groups" do
        get user_favorite_groups_path(@user), as: :json
        assert_response :success
        assert_equal([@favgroup.id], response.parsed_body.pluck("id"))
      end

      should "return 400 for a user_id param that is an array or hash" do
        get "/favorite_groups?user_id[]"
        assert_response 400

        get favorite_groups_path(user_id: [@user.id])
        assert_response 400

        get favorite_groups_path(user_id: { a: @user.id })
        assert_response 400
      end

      should "return 404 on /users/:id/favorite_groups if the ID isn't a whole number" do
        get "/users/#{@user.id},#{@mod_favgroup.creator_id}/favorite_groups.json"
        assert_response 404

        get "/users/#{@user.id}abc/favorite_groups"
        assert_response 404
      end

      should "search post IDs by regex" do
        get favorite_groups_path(format: :json, search: { any_post_id_matches_regex: "x" })
        assert_response :success
        assert_equal([], response.parsed_body)
      end
      should respond_to_search(name_matches: "beautiful smile").with { @mod_favgroup }
      should respond_to_search(name_matches: "smiling beauty").with { @mod_favgroup }

      should "order favgroups" do
        @favgroup.update!(name: "a favgroup")

        get favorite_groups_path(search: { order: "name" }), as: :json
        assert_equal([@favgroup.id, @mod_favgroup.id], response.parsed_body.pluck("id"))

        get favorite_groups_path(search: { order: "updated_at" }), as: :json
        assert_equal([@favgroup.id, @mod_favgroup.id], response.parsed_body.pluck("id"))

        get favorite_groups_path(search: { order: "created_at" }), as: :json
        assert_equal([@mod_favgroup.id, @favgroup.id], response.parsed_body.pluck("id"))
      end

      should respond_to_search(creator_name: -> { @mod_favgroup.creator.name }).with { @mod_favgroup }
      should respond_to_search(creator: { level: User::Levels::GOLD }).with { @favgroup }

      should respond_to_search(is_public: "false").as_user { @private_favgroup.creator }.with { @private_favgroup }
    end

    context "show action" do
      should "show public favgroups to anonymous users" do
        get favorite_group_path(@favgroup)

        assert_response :success
        assert_select "h1", text: /#{@favgroup.pretty_name}/
      end

      should "show private favgroups to the creator" do
        get_auth favorite_group_path(@private_favgroup), @user

        assert_response :success
        assert_select "h1", text: /#{@private_favgroup.pretty_name}/
      end

      should "show private favgroups to a superadmin" do
        get_auth favorite_group_path(@private_favgroup), create(:superadmin_user)

        assert_response :success
        assert_select "h1", text: /#{@private_favgroup.pretty_name}/
      end

      should "not show private favgroups to other users" do
        get_auth favorite_group_path(@private_favgroup), create(:admin_user)
        assert_response 403
      end

      should "only show private favgroups to the creator in the API" do
        get favorite_group_path(@private_favgroup, format: :json)
        assert_response 403

        get_auth favorite_group_path(@private_favgroup, format: :json), create(:admin_user)
        assert_response 403

        get_auth favorite_group_path(@private_favgroup, format: :json), @user
        assert_response :success
        assert_equal(@private_favgroup.id, response.parsed_body["id"])
      end

      # Delete it when the XML API is removed.
      should "not show private favgroups to other users in XML" do
        get_auth favorite_group_path(@private_favgroup, format: :xml), create(:admin_user)
        assert_response 403

        get_auth favorite_groups_path(format: :xml), create(:admin_user)
        assert_response :success
        assert_equal([@favgroup.id.to_s], response.parsed_body.xpath("favorite-groups/favorite-group/id").map(&:text))
      end

      should "link to the order page when the favgroup has up to 100 posts" do
        favgroup = build(:favorite_group, creator: @user, post_ids: (1..100).to_a).tap { |group| group.save!(validate: false) }
        get_auth favorite_group_path(favgroup), @user

        assert_response :success
        assert_select "a[href='#{edit_favorite_group_order_path(favgroup)}']", text: "Order"
      end
    end

    context "new action" do
      should "render" do
        get_auth new_favorite_group_path, @user

        assert_response :success
        assert_select "input[name='favorite_group[name]']"
        assert_select "input[type=hidden][name='favorite_group[is_public]'][value=true]"
        assert_select "input[type=checkbox][name='favorite_group[is_public]'][value=false]:not([checked])"
      end

      should "render the add to favorite group dialog for a post" do
        post = create(:post)
        get_auth new_favorite_group_path(post_id: post.id), @user
        assert_response :success

        get_auth new_favorite_group_path(post_id: post.id), @user, xhr: true, as: :js
        assert_response :success
        assert_includes response.body, "Danbooru.Dialog.open("
        assert_includes response.body, 'name=\"favorite_group[is_public]\" type=\"hidden\" value=\"true\"'
        assert_includes response.body, 'type=\"checkbox\" value=\"false\" name=\"favorite_group[is_public]\"'
      end

      should "return 404 for a nonexistent post and 400 for js without post_id" do
        get_auth new_favorite_group_path(post_id: 0), @user
        assert_response 404

        get_auth new_favorite_group_path, @user, xhr: true, as: :js
        assert_response 400
      end

      should "not allow banned or restricted users" do
        get_auth new_favorite_group_path, create(:banned_user)
        assert_response 403

        get_auth new_favorite_group_path, create(:restricted_user)
        assert_response 403
      end
    end

    context "create action" do
      should "return an error for a post ID that isn't a whole number" do
        post = create(:post)

        assert_no_difference("FavoriteGroup.count") do
          post_auth favorite_groups_path, @user, params: { favorite_group: { name: "xyz", post_ids: ["#{post.id}abc"] }}, as: :json
        end

        assert_response 422
      end

      should "return an error for a missing name" do
        assert_no_difference("FavoriteGroup.count") do
          post_auth favorite_groups_path, @user, params: { favorite_group: { is_public: true }}, as: :json
        end

        assert_response 422
      end

      should "create a favgroup owned by the user" do
        post = create(:post)
        post_auth favorite_groups_path, @user, params: { favorite_group: { name: "my favorites", post_ids_string: post.id.to_s }}

        favgroup = FavoriteGroup.last
        assert_redirected_to favorite_group_path(favgroup)
        assert_equal("my_favorites", favgroup.name)
        assert_equal(@user, favgroup.creator)
        assert_equal([post.id], favgroup.post_ids)
      end

      should "allow Gold users to create private favgroups" do
        post_auth favorite_groups_path(format: :json), @user, params: { favorite_group: { name: "foo", is_public: false }}, as: :json

        assert_response 201
        assert_equal(false, @user.favorite_groups.find_by(name: "foo").is_public?)
      end

      should "not allow Members to create private favgroups" do
        user = create(:user)

        post_auth favorite_groups_path(format: :json), user, params: { favorite_group: { name: "foo", is_public: false }}, as: :json
        assert_response 422
        assert_equal(["Can't enable privacy without a Gold account"], response.parsed_body.dig("errors", "base"))
        assert_equal(0, user.favorite_groups.count)
      end

      should "not allow banned or restricted users to create favgroups" do
        assert_no_difference("FavoriteGroup.count") do
          post_auth favorite_groups_path, create(:banned_user), params: { favorite_group: attributes_for(:favorite_group) }
          assert_response 403

          post_auth favorite_groups_path, create(:restricted_user), params: { favorite_group: attributes_for(:favorite_group) }
          assert_response 403
        end
      end

      should "rate limit invalid favgroups separately" do
        post_auth favorite_groups_path, @user, params: { favorite_group: { name: "" }}
        assert_rate_limit("favorite_group:create:invalid", per_minute: 60, burst: 10)
      end

      should "accept a JSON body that isn't wrapped in a favorite_group key" do
        post = create(:post)
        post_auth favorite_groups_path, @user, params: { name: "zz", post_ids: [post.id] }, as: :json

        assert_response 201
        assert_equal([post.id], FavoriteGroup.last.post_ids)
      end
    end

    context "edit action" do
      should "render" do
        get_auth edit_favorite_group_path(@favgroup), @user

        assert_response :success
        assert_select "input[name='favorite_group[name]'][value='#{@favgroup.pretty_name}']"
        assert_select "textarea[name='favorite_group[post_ids_string]']", text: @favgroup.post_ids_string
      end

      should "only let Gold users make a public favgroup private" do
        get_auth edit_favorite_group_path(@favgroup), @user
        assert_response :success
        assert_select "input[type=checkbox][name='favorite_group[is_public]'][value=false]:not([checked]):not([disabled])"

        get_auth edit_favorite_group_path(@private_favgroup), @user
        assert_response :success
        assert_select "input[type=checkbox][name='favorite_group[is_public]'][value=false][checked]:not([disabled])"

        @user.update!(level: User::Levels::MEMBER)
        get_auth edit_favorite_group_path(@favgroup), @user
        assert_response :success
        assert_select "input[type=checkbox][name='favorite_group[is_public]'][disabled]"
        assert_select "a[href='#{new_user_upgrade_path}']", text: "Upgrade to Gold to enable private favgroups"
      end

      should "let users below Gold make a private favgroup public" do
        @user.update!(level: User::Levels::MEMBER)

        get_auth edit_favorite_group_path(@private_favgroup), @user
        assert_response :success
        assert_select "input[type=checkbox][name='favorite_group[is_public]'][value=false][checked]:not([disabled])"
        assert_select "form", text: /you can't re-enable it without upgrading to Gold/
      end

      should "not allow banned or restricted users to edit their own favgroups" do
        banned_user = create(:banned_user)
        banned_favgroup = create(:favorite_group, creator: banned_user)
        get_auth edit_favorite_group_path(banned_favgroup), banned_user
        assert_response 403

        restricted_user = create(:restricted_user)
        restricted_favgroup = create(:favorite_group, creator: restricted_user)
        get_auth edit_favorite_group_path(restricted_favgroup), restricted_user
        assert_response 403
      end
    end

    context "update action" do
      should "update posts" do
        @posts = create_list(:post, 2)
        put_auth favorite_group_path(@favgroup), @user, params: { favorite_group: { name: "foo", post_ids: @posts.map(&:id).join(" ") }}

        assert_redirected_to @favgroup
        assert_equal("foo", @favgroup.reload.name)
        assert_equal(@posts.map(&:id), @favgroup.post_ids)
      end

      should "accept post IDs separated by commas or new lines" do
        posts = create_list(:post, 3)

        put_auth favorite_group_path(@favgroup), @user, params: { favorite_group: { post_ids_string: "#{posts[2].id},#{posts[0].id}\r\n#{posts[1].id}" }}

        assert_redirected_to @favgroup
        assert_equal([posts[2].id, posts[0].id, posts[1].id], @favgroup.reload.post_ids)
      end

      should "show an error for a nonexistent post" do
        put_auth favorite_group_path(@favgroup, format: "js"), @user, params: { favorite_group: { post_ids_string: "0" }}

        assert_js_notice(:error, "Can't add posts that don't exist: 0")
        assert_equal([], @favgroup.reload.post_ids)
      end

      should "not allow users to update favgroups belonging to other users" do
        put_auth favorite_group_path(@favgroup), create(:user), params: { favorite_group: { name: "foo" }}

        assert_response 403
        assert_not_equal("foo", @favgroup.reload.name)
      end

      should "not allow banned or restricted users to update their own favgroups" do
        banned_user = create(:banned_user)
        banned_favgroup = create(:favorite_group, creator: banned_user)
        put_auth favorite_group_path(banned_favgroup), banned_user, params: { favorite_group: { name: "foo" }}
        assert_response 403
        assert_not_equal("foo", banned_favgroup.reload.name)

        restricted_user = create(:restricted_user)
        restricted_favgroup = create(:favorite_group, creator: restricted_user)
        put_auth favorite_group_path(restricted_favgroup), restricted_user, params: { favorite_group: { name: "foo" }}
        assert_response 403
        assert_not_equal("foo", restricted_favgroup.reload.name)
      end

      should "keep the private checkbox unticked when a user below Gold makes a favgroup public with an invalid name" do
        @user.update!(level: User::Levels::MEMBER)
        put_auth favorite_group_path(@private_favgroup), @user, params: { favorite_group: { name: "foo,bar", is_public: true }}

        assert_response :success
        assert_equal(false, @private_favgroup.reload.is_public?)
        assert_select "input[type=checkbox][name='favorite_group[is_public]'][value=false]:not([checked]):not([disabled])"
      end

      should "not allow non-Gold users to enable private favgroups" do
        @member = create(:user)
        @member_favgroup = create(:favorite_group, creator: @member)
        put_auth favorite_group_path(@member_favgroup), @member, params: { favorite_group: { is_public: false }}

        assert_response :success
        assert_equal(true, @member_favgroup.reload.is_public?)
      end

      should "rate limit edits by the API limit of the user's level" do
        member = create(:user)

        put_auth favorite_group_path(create(:favorite_group, creator: member)), member, params: { favorite_group: { name: "foo" }}
        assert_rate_limit("favorite_groups:update", per_minute: 60, burst: 200)

        put_auth favorite_group_path(@favgroup), @user, params: { favorite_group: { name: "foo" }}
        assert_rate_limit("favorite_groups:update", per_minute: 240, burst: 200)
      end
    end

    context "destroy action" do
      should "delete the favgroup" do
        delete_auth favorite_group_path(@favgroup), @user
        assert_redirected_to favorite_groups_path(search: { creator_name: @user.name })
        assert_equal(false, FavoriteGroup.exists?(@favgroup.id))
      end

      should "not destroy favgroups belonging to other users" do
        delete_auth favorite_group_path(@favgroup), create(:user)
        assert_response 403
        assert_equal(true, FavoriteGroup.exists?(@favgroup.id))
      end

      should "not allow banned or restricted users to destroy their own favgroups" do
        banned_user = create(:banned_user)
        banned_favgroup = create(:favorite_group, creator: banned_user)
        delete_auth favorite_group_path(banned_favgroup), banned_user
        assert_response 403
        assert(FavoriteGroup.exists?(banned_favgroup.id))

        restricted_user = create(:restricted_user)
        restricted_favgroup = create(:favorite_group, creator: restricted_user)
        delete_auth favorite_group_path(restricted_favgroup), restricted_user
        assert_response 403
        assert(FavoriteGroup.exists?(restricted_favgroup.id))
      end
    end

    context "add_post action" do
      should "return 400 for a post_id param that isn't a string or integer" do
        put_auth add_post_favorite_group_path(@favgroup), @user, params: { post_id: [create(:post).id] }, as: :json
        assert_response 400

        put_auth remove_post_favorite_group_path(@favgroup), @user, params: { post_id: { a: 1 }}, as: :json
        assert_response 400
      end

      should "add the post to the favgroup" do
        @post = create(:post)
        put_auth add_post_favorite_group_path(@favgroup), @user, params: { post_id: @post.id, format: "js" }

        assert_response :success
        assert_equal([@post.id], @favgroup.reload.post_ids)
      end

      should "not add posts to favgroups belonging to other users" do
        @post = create(:post)
        put_auth add_post_favorite_group_path(@favgroup), create(:user), params: { post_id: @post.id, format: "js" }

        assert_response 403
        assert_equal([], @favgroup.reload.post_ids)
      end

      should "not allow banned or restricted users to add posts to their own favgroups" do
        @post = create(:post)

        banned_user = create(:banned_user)
        banned_favgroup = create(:favorite_group, creator: banned_user)
        put_auth add_post_favorite_group_path(banned_favgroup), banned_user, params: { post_id: @post.id, format: "js" }
        assert_response 403
        assert_equal([], banned_favgroup.reload.post_ids)

        restricted_user = create(:restricted_user)
        restricted_favgroup = create(:favorite_group, creator: restricted_user)
        put_auth add_post_favorite_group_path(restricted_favgroup), restricted_user, params: { post_id: @post.id, format: "js" }
        assert_response 403
        assert_equal([], restricted_favgroup.reload.post_ids)
      end
    end

    context "remove_post action" do
      should "remove the post from the favgroup" do
        @post = create(:post)
        @favgroup.add(@post)
        assert_equal([@post.id], @favgroup.reload.post_ids)

        put_auth remove_post_favorite_group_path(@favgroup), @user, params: { post_id: @post.id, format: "js" }

        assert_response :success
        assert_equal([], @favgroup.reload.post_ids)
      end

      should "keep the other posts when removing a post that isn't in the group" do
        posts = create_list(:post, 2)
        favgroup = create(:favorite_group, creator: @user, post_ids: [posts.first.id])

        put_auth remove_post_favorite_group_path(favgroup), @user, params: { post_id: posts.second.id }, xhr: true

        assert_response :success
        assert_equal([posts.first.id], favgroup.reload.post_ids)
      end

      should "not remove posts from favgroups belonging to other users" do
        @post = create(:post)
        @favgroup.add(@post)
        assert_equal([@post.id], @favgroup.reload.post_ids)

        put_auth remove_post_favorite_group_path(@favgroup), create(:user), params: { post_id: @post.id, format: "js" }

        assert_response 403
        assert_equal([@post.id], @favgroup.reload.post_ids)
      end

      should "not allow banned or restricted users to remove posts from their own favgroups" do
        @post = create(:post)

        banned_user = create(:banned_user)
        banned_favgroup = create(:favorite_group, creator: banned_user, post_ids: [@post.id])
        put_auth remove_post_favorite_group_path(banned_favgroup), banned_user, params: { post_id: @post.id, format: "js" }
        assert_response 403
        assert_equal([@post.id], banned_favgroup.reload.post_ids)

        restricted_user = create(:restricted_user)
        restricted_favgroup = create(:favorite_group, creator: restricted_user, post_ids: [@post.id])
        put_auth remove_post_favorite_group_path(restricted_favgroup), restricted_user, params: { post_id: @post.id, format: "js" }
        assert_response 403
        assert_equal([@post.id], restricted_favgroup.reload.post_ids)
      end
    end

    context "edit order action" do
      should "render" do
        get_auth edit_favorite_group_order_path(@favgroup), @user

        assert_response :success
        assert_select "h1", text: "Order Favorite Group: #{@favgroup.pretty_name}"
        assert_select "#ordering-form input[type=submit]"
      end

      should "show a text box instead of thumbnails for a large favgroup" do
        @favgroup.update!(post_ids: create_list(:post, 2).pluck(:id))

        get_auth edit_favorite_group_order_path(@favgroup), @user
        assert_response :success
        assert_select "#sortable article.post-preview", count: 2
        assert_select "textarea[name='favorite_group[post_ids_string]']", count: 0

        stub_const(FavoriteGroup, :ORDER_LIMIT, 1) do
          get_auth edit_favorite_group_order_path(@favgroup), @user
          assert_response :success
          assert_select "#sortable", count: 0
          assert_select "textarea[name='favorite_group[post_ids_string]']", text: @favgroup.post_ids.join(" ")
        end
      end

      should "not allow banned or restricted users to edit order of their own favgroups" do
        banned_user = create(:banned_user)
        banned_favgroup = create(:favorite_group, creator: banned_user)
        get_auth edit_favorite_group_order_path(banned_favgroup), banned_user
        assert_response 403

        restricted_user = create(:restricted_user)
        restricted_favgroup = create(:favorite_group, creator: restricted_user)
        get_auth edit_favorite_group_order_path(restricted_favgroup), restricted_user
        assert_response 403
      end
    end
  end
end
