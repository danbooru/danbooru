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
      should "list favorites as JSON" do
        get favorites_path, as: :json

        assert_response :success
        assert_equal([@faved_post.id], response.parsed_body.pluck("post_id"))
      end

      should "only show favorited posts" do
        get favorites_path

        assert_response :success
        assert_select "#post_#{@faved_post.id}"
        assert_select "#post_#{@post.id}", count: 0
      end

      should "render for /favorites?variant=tooltip" do
        get post_favorites_path(@post, variant: "tooltip")
        assert_response :success
        assert_select "#page", count: 0
        assert_select "#page-footer", count: 0
      end

      should "render a tooltip for the post_id and search[post_id] params" do
        get favorites_path(variant: "tooltip", post_id: @faved_post.id)
        assert_response :success
        assert_select ".favorites-tooltip", count: 1

        get favorites_path(variant: "tooltip", search: { post_id: @faved_post.id })
        assert_response :success
        assert_select ".favorites-tooltip", count: 1
      end

      should "return a 404 for a tooltip without a post" do
        get favorites_path(variant: "tooltip")
        assert_response 404

        get favorites_path(search: { post_id: 0 }, variant: "tooltip")
        assert_response 404
      end

      should "render for /users/:id/favorites" do
        other_favorite = create(:favorite)
        get user_favorites_path(@user)

        assert_response :success
        assert_select "#post_#{@faved_post.id}"
        assert_select "#post_#{other_favorite.post_id}", count: 0
      end

      should "render for /posts/:id/favorites" do
        other_favorite = create(:favorite)
        get post_favorites_path(@faved_post)

        assert_response :success
        assert_select "td a.user", text: @user.pretty_name
        assert_select "td a.user", text: other_favorite.user.pretty_name, count: 0
      end

      should "render for /favorites?search[user_name]=<name>" do
        other_favorite = create(:favorite)
        get favorites_path(search: { user_name: @user.name })

        assert_response :success
        assert_select "#post_#{@faved_post.id}"
        assert_select "#post_#{other_favorite.post_id}", count: 0
      end

      should "find no favorites for a user that doesn't exist" do
        favorite = create(:favorite)

        get favorites_path(search: { user_name: favorite.user.name }), as: :json
        assert_equal([favorite.id], response.parsed_body.pluck("id"))

        get favorites_path(search: { user_name: "does_not_exist" }), as: :json
        assert_response :success
        assert_equal([], response.parsed_body)

        get favorites_path(search: { user_name: "does_not_exist" })
        assert_response :success
        assert_select "article.post-preview", count: 0
      end

      should "only link to pages that exist when searching for a post's favorites" do
        create_list(:favorite, 2, post: @post)

        get favorites_path(search: { post_id: @post.id }, limit: 1)

        assert_response :success
        assert_equal(["2"], css_select(".paginator a.paginator-page").map { |link| link.text.strip }.uniq)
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

      should "search for a list of post IDs" do
        create(:favorite, post: @post)
        create(:favorite)

        get favorites_path(search: { post_id: "#{@post.id},#{@faved_post.id}" }), as: :json
        assert_response :success
        assert_equal([@post.id, @faved_post.id].sort, response.parsed_body.pluck("post_id").sort)
      end

      should "search for a list of user IDs" do
        other_user = create(:user)
        create(:favorite, post: @post, user: other_user)
        create(:favorite)

        get favorites_path(search: { user_id: "#{@user.id},#{other_user.id}" }), as: :json
        assert_response :success
        assert_equal([@user.id, other_user.id].sort, response.parsed_body.pluck("user_id").sort)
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

      should "keep favorites private after the user is demoted from Gold and saves their settings" do
        favorite = create(:private_favorite)
        user = favorite.user
        user.update!(level: User::Levels::MEMBER)

        put_auth settings_path(tab: "advanced"), user, params: { user: { enable_private_favorites: "1", per_page: "30" }}
        assert_redirected_to settings_path(tab: "advanced")
        assert_equal(30, user.reload.per_page)

        get favorites_path(search: { user_id: user.id }, format: :json)
        assert_equal([favorite.id], response.parsed_body.pluck("id"))

        get_auth favorites_path(search: { user_id: user.id }, format: :json), create(:user)
        assert_response :success
        assert_equal([], response.parsed_body)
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

      should "not count the vote twice when favoriting a post the user already upvoted" do
        vote = create(:post_vote, post: @post, user: @user, score: 1)

        post_auth favorites_path(post_id: @post.id), @user, as: :json

        assert_response 201
        assert_equal(1, @post.reload.fav_count)
        assert_equal(1, @post.score)
        assert_equal(1, @post.up_score)
        assert_equal([vote.id], @post.votes.active.pluck(:id))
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
        mod_topic = create(:mod_up_forum_topic)
        create(:forum_post, topic: mod_topic, body: "mod-only [[#{tag.name}]]")
        create(:forum_post, body: "deleted [[#{tag.name}]]", is_deleted: true)

        post_auth favorites_path(post_id: @post.id, only: "id,ai_tags[tag[dtext_links[model[body]]]]"), @user, as: :json

        assert_response :success
        assert_equal([], response.parsed_body.dig("ai_tags", 0, "tag", "dtext_links"))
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

      should "rate limit favorites by voting experience" do
        post_auth favorites_path(post_id: @post.id), @user, xhr: true
        assert_rate_limit("favorites:write", per_minute: 8, burst: 10)

        create(:post_vote, user: @user)
        travel(25.hours)
        post_auth favorites_path(post_id: create(:post).id), @user, xhr: true
        assert_rate_limit("favorites:write", per_minute: 60, burst: 20)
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

      should "return 404 for a post ID that isn't a whole number" do
        delete_auth favorite_path("#{@faved_post.id}abc"), @user, xhr: true

        assert_response 404
        assert_equal(1, @faved_post.favorites.count)
      end

      should "remove the favorite over HTML" do
        delete_auth favorite_path(@faved_post.id), @user

        assert_redirected_to @faved_post
        assert_equal(0, @faved_post.favorites.count)
      end

      should "return 204 and keep the post when removing a favorite as JSON" do
        delete_auth favorite_path(@faved_post.id, format: :json), @user

        assert_response 204
        assert_equal(0, @faved_post.reload.favorites.count)
        assert_equal(0, @faved_post.fav_count)
        assert_equal(false, @faved_post.is_deleted?)
      end

      should "keep the user's downvote when unfavoriting a post they downvoted after favoriting it" do
        post_auth post_post_votes_path(post_id: @faved_post.id, score: -1), @user, as: :json
        assert_response 201
        assert_equal(-1, @faved_post.reload.score)

        delete_auth favorite_path(@faved_post.id), @user, as: :json

        assert_response :success
        assert_equal(0, @faved_post.reload.fav_count)
        assert_equal(-1, @faved_post.score)
        assert_equal(0, @faved_post.up_score)
        assert_equal([-1], @faved_post.votes.active.pluck(:score))
      end

      should "allow banned users to destroy favorites" do
        @banned_user = create(:banned_user)
        create(:favorite, post: @faved_post, user: @banned_user)

        assert_difference [-> { @faved_post.favorites.count }, -> { @faved_post.reload.fav_count }, -> { @banned_user.reload.favorite_count }], -1 do
          delete_auth favorite_path(@faved_post.id), @banned_user, xhr: true
          assert_response :success
        end
      end

      should "remove the favorite from a post hidden by safe mode" do
        user = create(:user)
        post = create(:post, rating: "e")
        create(:favorite, post: post, user: user)
        user.update!(enable_safe_mode: true)

        # Safe mode is on, so the post can't be favorited.
        post_auth favorites_path(post_id: create(:post, rating: "e").id), user, as: :json
        assert_response 403

        delete_auth favorite_path(post.id), user, xhr: true
        assert_response :success
        assert_equal(0, post.favorites.count)
        assert_equal(0, post.reload.fav_count)
      end
    end
  end
end
