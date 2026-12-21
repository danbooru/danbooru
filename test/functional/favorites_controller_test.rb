require "test_helper"

class FavoritesControllerTest < ActionDispatch::IntegrationTest
  context "The favorites controller" do
    setup do
      @user = create(:user)
      @post = create(:post)
      @faved_post = create(:post)
      create(:favorite, post: @faved_post, user: @user)
    end

    context "index action" do
      should "render for json" do
        get favorites_path, as: :json
        assert_response :success
      end

      should "render for html" do
        get favorites_path
        assert_response :success
      end

      should "render for /favorites?variant=tooltip" do
        get post_favorites_path(@post, variant: "tooltip")
        assert_response :success
        assert_select "#page", count: 0
        assert_select "#page-footer", count: 0
      end

      should "render for /users/:id/favorites" do
        get user_favorites_path(@user)
        assert_response :success
      end

      should "render for /posts/:id/favorites" do
        get post_favorites_path(@faved_post)
        assert_response :success
      end

      should "render for /favorites?search[user_name]=<name>" do
        get favorites_path(search: { user_name: @user.name })
        assert_response :success
      end

      context "for a user with private favorites" do
        setup do
          @private_favorite = create(:private_favorite)
        end

        should "hide the favorites from anonymous users" do
          get favorites_path

          assert_response :success
          assert_select "tbody tr", count: 1
          assert_select "tr#favorite-#{@private_favorite.id}", count: 0
        end

        should "hide the favorites from other members" do
          get_auth favorites_path, @user

          assert_response :success
          assert_select "tbody tr", count: 1
          assert_select "tr#favorite-#{@private_favorite.id}", count: 0
        end

        should "hide the favorites from moderators" do
          get_auth favorites_path, create(:moderator_user)

          assert_response :success
          assert_select "tbody tr", count: 1
          assert_select "tr#favorite-#{@private_favorite.id}", count: 0
        end

        should "show the favorites to their owner" do
          get_auth favorites_path, @private_favorite.user

          assert_response :success
          assert_select "tr#favorite-#{@private_favorite.id}", count: 1
        end

        should "show the favorites to admins" do
          get_auth favorites_path, create(:admin_user)

          assert_response :success
          assert_select "tr#favorite-#{@private_favorite.id}", count: 1
        end

        context "in the API" do
          favorites = respond_to_search(user_id: -> { @private_favorite.user_id })

          should favorites.with { [] }
          should favorites.as_user { @user }.with { [] }
          should favorites.as_user { create(:moderator_user) }.with { [] }
          should favorites.as_user { @private_favorite.user }.with { @private_favorite }
          should favorites.as_user { create(:admin_user) }.with { @private_favorite }
        end
      end

      should "return 400 for a post_id param that is an array or hash" do
        get favorites_path(post_id: [@post.id])
        assert_response 400

        get favorites_path(post_id: { a: @post.id })
        assert_response 400
      end

      should "return 400 for a user_id param that is an array or hash" do
        get favorites_path(user_id: [@user.id])
        assert_response 400

        get favorites_path(user_id: { a: @user.id })
        assert_response 400
      end

      should "return 422 for a search[post_id] param that is an array or hash" do
        get favorites_path(search: { post_id: [@post.id] })
        assert_response 422

        get favorites_path(search: { post_id: { a: @post.id }})
        assert_response 422
      end

      should "return 422 for a search[user_id] param that is an array or hash" do
        get favorites_path(search: { user_id: [@user.id] })
        assert_response 422

        get favorites_path(search: { user_id: { a: @user.id }})
        assert_response 422
      end

      should "return 422 for a search[user_name] param that is an array or hash" do
        get favorites_path(search: { user_name: [@user.name] })
        assert_response 422

        get favorites_path(search: { user_name: { a: @user.name }})
        assert_response 422
      end
    end

    context "create action" do
      should "create a favorite for the current user" do
        assert_difference [-> { @post.favorites.count }, -> { @post.reload.fav_count }, -> { @user.reload.favorite_count }], 1 do
          post_auth favorites_path(post_id: @post.id), @user, xhr: true
          assert_response :success
          assert_js_notice(:info, "You have favorited this post")
        end
      end

      should "create a favorite over HTML" do
        post_auth favorites_path(post_id: @post.id), @user

        assert_redirected_to @post
        assert_equal(1, @post.favorites.count)
      end

      should "return 404 for a nonexistent post" do
        post_auth favorites_path(post_id: 0), @user, as: :json
        assert_response 404
      end

      should "return 400 for a missing post" do
        post_auth favorites_path, @user, as: :json
        assert_response 400
      end

      should "not allow creating duplicate favorites" do
        create(:favorite, post: @post, user: @user)

        assert_no_difference [-> { @post.favorites.count }, -> { @post.reload.fav_count }, -> { @user.reload.favorite_count }] do
          post_auth favorites_path(post_id: @post.id), @user, xhr: true
          assert_response :success
          assert_js_notice(:error, "You have already favorited this post")
        end
      end

      should "return 422 for a duplicate favorite created at the same time as another one" do
        create(:favorite, post: @post, user: @user)
        Favorite.any_instance.stubs(:valid?).returns(true)

        assert_no_difference [-> { @post.favorites.count }, -> { @post.reload.fav_count }, -> { @user.reload.favorite_count }] do
          post_auth favorites_path(post_id: @post.id), @user, as: :json
        end

        assert_response 422
        assert_equal("That record already exists.", response.parsed_body["message"])
      end

      should "not include records the user can't see with only=" do
        tag = create(:tag)
        create(:ai_tag, tag: tag, media_asset: @post.media_asset)
        create(:tag_alias, antecedent_name: "mod_only", consequent_name: tag.name, forum_post: create(:forum_post, topic: create(:mod_up_forum_topic), body: "mod-only"))
        create(:tag_alias, antecedent_name: "deleted", consequent_name: tag.name, forum_post: create(:forum_post, body: "deleted", is_deleted: true))
        create(:tag_alias, antecedent_name: "visible", consequent_name: tag.name, forum_post: create(:forum_post, body: "visible"))

        post_auth favorites_path(post_id: @post.id, only: "id,ai_tags[tag[consequent_aliases[antecedent_name,forum_post[body]]]]"), @user, as: :json

        assert_response :success
        aliases = response.parsed_body.dig("ai_tags", 0, "tag", "consequent_aliases")
        assert_equal({ "mod_only" => nil, "deleted" => nil, "visible" => "visible" }, aliases.to_h { |tag_alias| [tag_alias["antecedent_name"], tag_alias.dig("forum_post", "body")] })
      end

      should "not allow banned users to create favorites" do
        @banned_user = create(:banned_user)

        assert_difference [-> { @post.favorites.count }, -> { @post.reload.fav_count }, -> { @banned_user.reload.favorite_count }], 0 do
          post_auth favorites_path(post_id: @post.id), @banned_user, xhr: true
          assert_response 403
        end
      end

      should "not allow restricted users to create favorites" do
        @restricted_user = create(:restricted_user)

        assert_difference [-> { @post.favorites.count }, -> { @post.reload.fav_count }, -> { @restricted_user.reload.favorite_count }], 0 do
          post_auth favorites_path(post_id: @post.id), @restricted_user, xhr: true
          assert_response 403
        end
      end

      should "not allow anonymous users to create favorites" do
        assert_no_difference [-> { @post.favorites.count }, -> { @post.reload.fav_count }] do
          post favorites_path(post_id: @post.id), xhr: true
          assert_response 403
        end
      end

      should "not allow members to favorite a banned post" do
        @post.update!(is_banned: true)

        assert_no_difference [-> { @post.favorites.count }, -> { @post.reload.fav_count }, -> { @user.reload.favorite_count }] do
          post_auth favorites_path(post_id: @post.id), @user, as: :json
          assert_response 403
        end
      end

      should "allow approvers to favorite a banned post" do
        @post.update!(is_banned: true)
        @approver = create(:approver)

        assert_difference [-> { @post.favorites.count }, -> { @post.reload.fav_count }, -> { @approver.reload.favorite_count }], 1 do
          post_auth favorites_path(post_id: @post.id), @approver, as: :json
          assert_response 201
        end
      end

      should "not allow members to favorite a level-restricted post" do
        stub_const(Post, :RESTRICTED_TAGS_REGEX, /(?:^| )restricted_tag(?:$| )/) do
          @post.update!(tag_string: "restricted_tag")

          assert_no_difference [-> { @post.favorites.count }, -> { @post.reload.fav_count }, -> { @user.reload.favorite_count }] do
            post_auth favorites_path(post_id: @post.id), @user, as: :json
            assert_response 403
          end
        end
      end

      should "allow gold users to favorite a level-restricted post" do
        stub_const(Post, :RESTRICTED_TAGS_REGEX, /(?:^| )restricted_tag(?:$| )/) do
          @post.update!(tag_string: "restricted_tag")
          @gold_user = create(:gold_user)

          assert_difference [-> { @post.favorites.count }, -> { @post.reload.fav_count }, -> { @gold_user.reload.favorite_count }], 1 do
            post_auth favorites_path(post_id: @post.id), @gold_user, as: :json
            assert_response 201
          end
        end
      end

      should "not allow favoriting a post hidden by safe mode" do
        @post.update!(rating: "e")
        CurrentUser.stubs(:safe_mode?).returns(true)

        assert_no_difference [-> { @post.favorites.count }, -> { @post.reload.fav_count }, -> { @user.reload.favorite_count }] do
          post_auth favorites_path(post_id: @post.id), @user, as: :json
          assert_response 403
        end
      end
    end

    context "destroy action" do
      should "remove the favorite for the current user" do
        delete_auth favorite_path(@faved_post.id), @user, xhr: true

        assert_response :success
        assert_js_notice(:info, "You have unfavorited this post")
        assert_equal(0, @faved_post.favorites.count)
        assert_equal(0, @faved_post.reload.fav_count)
        assert_equal(0, @faved_post.votes.active.count)
        assert_equal(1, @faved_post.votes.deleted.count)
        assert_equal(0, @user.reload.favorite_count)
      end

      should "remove the favorite over HTML" do
        delete_auth favorite_path(@faved_post.id), @user

        assert_redirected_to @faved_post
        assert_equal(0, @faved_post.favorites.count)
      end

      should "allow banned users to destroy favorites" do
        @banned_user = create(:banned_user)
        create(:favorite, post: @faved_post, user: @banned_user)

        assert_difference [-> { @faved_post.favorites.count }, -> { @faved_post.reload.fav_count }, -> { @banned_user.reload.favorite_count }], -1 do
          delete_auth favorite_path(@faved_post.id), @banned_user, xhr: true
          assert_response :success
        end
      end
    end
  end
end
