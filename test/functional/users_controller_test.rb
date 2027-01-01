require "test_helper"

class UsersControllerTest < ActionDispatch::IntegrationTest
  context "The users controller" do
    setup do
      @user = create(:user)
    end

    context "index action" do
      should "return 422 for name params that aren't strings" do
        get users_path(search: { name: ["foo"] }), as: :json
        assert_response 422

        get users_path(search: { name_matches: { a: "foo" }}), as: :json
        assert_response 422

        get users_path(search: { any_name_matches: ["foo"] }), as: :json
        assert_response 422

        get users_path(search: { name_or_past_name_matches: ["foo"] }), as: :json
        assert_response 422
      end

      should "return 422 for level params that aren't strings or integers" do
        get users_path, params: { search: { min_level: ["1"] }}, as: :json
        assert_response 422
        assert_equal("min_level must be an integer", response.parsed_body["message"])

        get users_path, params: { search: { max_level: { a: "1" }}}, as: :json
        assert_response 422

        get users_path, params: { search: { min_level: "1_000" }}, as: :json
        assert_response 422
      end

      should "return 422 for invalid is_banned values" do
        get users_path, params: { search: { is_banned: "abc" }}, as: :json

        assert_response 422
        assert_equal("is_banned must be true or false", response.parsed_body["message"])
      end

      setup do
        @mod_user = create(:moderator_user)
        @other_user = create(:contributor_user, inviter: @mod_user, created_at: 2.weeks.ago)
        @uploader = create(:user, created_at: 2.weeks.ago)
      end

      should "list the users" do
        get users_path

        assert_response :success
        assert_select "td a", text: @other_user.pretty_name
      end

      should "label banned users" do
        banned = create(:banned_user)
        get users_path(search: { name: banned.name })

        assert_response :success
        assert_select "tbody tr", text: /Banned/
      end

      should "not show last IPs to moderators" do
        @user.update!(last_ip_addr: "8.8.8.8")
        get_auth users_path, @mod_user

        assert_response :success
        assert_select "tr[data-id='#{@user.id}']", count: 1
        assert_no_match(/8\.8\.8\./, response.body)
      end

      should "not show last seen times to regular users" do
        get_auth users_path, @user

        assert_response :success
        assert_select "td.last-seen-column", count: 0
      end

      should "only link to actions the current user can take" do
        get_auth users_path, @user
        assert_response :success
        assert_select "tr[data-id='#{@uploader.id}'] a[href='#{new_dmail_path(dmail: { to_id: @uploader.id })}']"
        assert_select "tbody a", text: /Give Feedback/, count: 0
        assert_select "tbody a", text: /Edit User/, count: 0
        assert_select "tbody a", text: /Ban User/, count: 0

        get_auth users_path, create(:gold_user)
        assert_response :success
        assert_select "tr[data-id='#{@uploader.id}'] a[href='#{new_user_feedback_path(user_feedback: { user_id: @uploader.id })}']", text: /Give Feedback/
        assert_select "tbody a", text: /Ban User/, count: 0

        get_auth users_path, @mod_user
        assert_response :success
        assert_select "tr[data-id='#{@uploader.id}'] a[href='#{edit_admin_user_path(@uploader)}']", text: /Edit User/
        assert_select "tr[data-id='#{@uploader.id}'] a[href='#{new_ban_path(ban: { user_id: @uploader.id })}']", text: /Ban User/
        assert_select "tr[data-id='#{@mod_user.id}'] a", text: /Ban User/, count: 0
      end

      should "render for a sitemap" do
        get users_path(format: :sitemap)
        assert_response :success
        assert_equal(User.count, response.parsed_body.css("urlset url loc").size)
      end

      context "searching by updated_at" do
        setup do
          @search = { id: @user.id, updated_at: ">#{1.hour.ago.iso8601}" }
        end

        should "not find other users for anonymous users" do
          get users_path, params: { search: @search }, as: :json

          assert_response :success
          assert_equal([], response.parsed_body.pluck("id"))
        end

        should "not find other users for members" do
          get_auth users_path, create(:user), params: { search: @search }, as: :json

          assert_response :success
          assert_equal([], response.parsed_body.pluck("id"))
        end

        should "not find other users through searches of other models" do
          comment = create(:comment, creator: @user)
          get comments_path, params: { search: { creator: @search }}, as: :json

          assert_response :success
          assert_equal([], response.parsed_body.pluck("id"))

          get_auth comments_path, @mod_user, params: { search: { creator: @search }}, as: :json

          assert_response :success
          assert_equal([comment.id], response.parsed_body.pluck("id"))
        end

        should "find the user themselves" do
          get_auth users_path, @user, params: { search: @search }, as: :json

          assert_response :success
          assert_equal([@user.id], response.parsed_body.pluck("id"))
        end

        should "find other users for moderators" do
          get_auth users_path, @mod_user, params: { search: @search }, as: :json

          assert_response :success
          assert_equal([@user.id], response.parsed_body.pluck("id"))
        end
      end

      should "sort users with the same count by id" do
        users = [create(:user, name: "ordertemp"), create(:user, name: "orderzeta"), create(:user, name: "orderalpha")]
        users.first.update!(name: "orderbeta")
        ids = users.map(&:id).reverse

        get users_path, params: { search: { name_matches: "order*", order: "post_upload_count" }}, as: :json
        assert_equal(ids, response.parsed_body.pluck("id"))

        get users_path, params: { search: { name_matches: "order*", order: "note_count" }}, as: :json
        assert_equal(ids, response.parsed_body.pluck("id"))

        get users_path, params: { search: { name_matches: "order*", order: "post_update_count" }}, as: :json
        assert_equal(ids, response.parsed_body.pluck("id"))
      end

      context "searching by favorite_count" do
        setup do
          @private_user = create(:gold_user, enable_private_favorites: true, favorite_count: 42)
          @public_user = create(:gold_user, favorite_count: 42)
          @search = { favorite_count: 42 }
        end

        should "not find other users with private favorites" do
          get users_path, params: { search: @search }, as: :json
          assert_response :success
          assert_equal([@public_user.id], response.parsed_body.pluck("id"))

          get_auth users_path, @mod_user, params: { search: @search }, as: :json
          assert_response :success
          assert_equal([@public_user.id], response.parsed_body.pluck("id"))
        end

        should "not find other users with private favorites through searches of other models" do
          create(:comment, creator: @private_user)
          comment = create(:comment, creator: @public_user)
          get comments_path, params: { search: { creator: @search }}, as: :json

          assert_response :success
          assert_equal([comment.id], response.parsed_body.pluck("id"))
        end

        should "find users with private favorites for the user themselves and admins" do
          [@private_user, create(:admin_user)].each do |user|
            get_auth users_path, user, params: { search: @search }, as: :json

            assert_response :success
            assert_equal([@private_user.id, @public_user.id], response.parsed_body.pluck("id").sort)
          end
        end
      end

      context "for the name parameter" do
        should "redirect to the user's profile" do
          get users_path, params: { name: @user.name }
          assert_redirected_to(@user)
        end

        should "be case-insensitive when redirecting to the user's profile" do
          get users_path, params: { name: @user.name.capitalize }
          assert_redirected_to(@user)
        end

        should "redirect to the user when logged-in and when given one of the their past names" do
          name_change = create(:user_name_change_request, user: @user)

          get_auth users_path, @other_user, params: { name: name_change.original_name }
          assert_redirected_to(@user)
        end

        should "redirect to the user currently using the name when another user previously used the same name" do
          create(:user_name_change_request, original_name: @user.name)

          get_auth users_path, @other_user, params: { name: @user.name }
          assert_redirected_to(@user)
        end

        should "return the users who previously used the name when nobody is currently it and when multiple people used the same name in the past" do
          name = SecureRandom.uuid.first(20)
          user1 = create(:user_name_change_request, original_name: name).user
          user2 = create(:user_name_change_request, original_name: name).user

          get_auth users_path(format: :json), @other_user, params: { name: name }
          assert_response :success
          assert_equal([user2.id, user1.id], response.parsed_body.pluck("id"))
        end

        should "not redirect to a deleted user when given their past name" do
          @user.update!(name: "user_#{@user.id}", is_deleted: true)

          get_auth users_path, @other_user, params: { name: @user.name_before_last_save }

          assert_response :success
          assert_select "#user-#{@user.id}", count: 0
        end

        should "not redirect to the user when logged out and when given one of their past names" do
          name_change = create(:user_name_change_request, user: @user)

          get users_path, params: { name: name_change.original_name }

          assert_response :success
          assert_select "#user-#{@user.id}", count: 0
        end

        should "return an empty search when given a nonexistent name" do
          get users_path, params: { name: "nobody" }
          assert_response :success
          assert_select "tbody tr", count: 0
        end

        context "for a user tooltip" do
          should "redirect to the user's profile" do
            get users_path, params: { name: @user.name, variant: "tooltip" }
            assert_redirected_to(user_path(@user, variant: "tooltip"))
          end

          should "return 404 when the name was used by multiple previous users" do
            name = SecureRandom.uuid.first(20)
            create(:user_name_change_request, original_name: name)
            create(:user_name_change_request, original_name: name)

            get_auth users_path, @other_user, params: { name: name, variant: "tooltip" }
            assert_response 404
          end

          should "return 404 when the user doesn't exist" do
            get users_path, params: { name: "nobody", variant: "tooltip" }
            assert_response 404
          end

          should "redirect to the user's tooltip when given one of their past names" do
            name_change = create(:user_name_change_request, user: @user)

            get_auth users_path, @other_user, params: { name: name_change.original_name, variant: "tooltip" }
            assert_redirected_to(user_path(@user, variant: "tooltip"))
          end
        end

        should "redirect to the user's JSON in the API" do
          user = create(:user)
          get users_path(name: user.name, format: :json)
          assert_redirected_to user_path(user, format: :json)

          follow_redirect!
          assert_response :success
          assert_equal(user.name, response.parsed_body["name"])
        end
      end

      should respond_to_search.with { [@uploader, @other_user, @mod_user, @user, User.system] }
      should respond_to_search(min_level: User::Levels::BUILDER).with { [@other_user, @mod_user, User.system] }
      should respond_to_search(name_matches: -> { @mod_user.name }).with { @mod_user }
      should respond_to_search(max_level: User::Levels::MEMBER).with { [@uploader, @user] }
      should respond_to_search(min_level: "99999999999999999999").with { [] }
      should respond_to_search(max_level: "-99999999999999999999").with { [] }

      should "order users by the number of note edits" do
        user1 = create(:user, note_update_count: 3, post_update_count: 10)
        user2 = create(:user, note_update_count: 2, post_update_count: 20)
        user3 = create(:user, note_update_count: 1, post_update_count: 30)

        get users_path(search: { id: "#{user1.id},#{user2.id},#{user3.id}", order: "note_count" }), as: :json
        assert_response :success
        assert_equal([user1.id, user2.id, user3.id], response.parsed_body.pluck("id"))
      end

      should "search for banned users" do
        banned_user = create(:ban).user

        get users_path(search: { is_banned: true }), as: :json
        assert_equal([banned_user.id], response.parsed_body.pluck("id"))

        get users_path(search: { is_banned: false, max_level: User::Levels::MEMBER }), as: :json
        assert_equal([@uploader.id, @user.id], response.parsed_body.pluck("id"))

        get users_path, params: { search: { is_banned: false, max_level: User::Levels::MEMBER }}, as: :json
        assert_response :success
        assert_equal([@uploader.id, @user.id], response.parsed_body.pluck("id"))
      end

      should "search for users by their current and past names" do
        renamed_user = create(:user, name: "new_name")
        create(:user_name_change_request, user: renamed_user, original_name: "old_name", desired_name: "new_name")

        get users_path(search: { any_name_matches: "new_name" }), as: :json
        assert_equal([renamed_user.id], response.parsed_body.pluck("id"))

        get_auth users_path(search: { any_name_matches: "old_name" }), @mod_user, as: :json
        assert_equal([renamed_user.id], response.parsed_body.pluck("id"))
      end

      should "order users by name" do
        user1 = create(:user, name: "order_a")
        user3 = create(:user, name: "order_c")
        user2 = create(:user, name: "order_b")

        get users_path(search: { name_matches: "order_*", order: "name" }), as: :json
        assert_equal([user1.id, user2.id, user3.id], response.parsed_body.pluck("id"))
      end

      context "using includes" do
        setup do
          as(@uploader) { @post = create(:flagged_post, tag_string: "touhou", uploader: @uploader) }
          as(@user) do
            create(:note, post: @post)
            create(:artist_commentary, post: @post)
            create(:artist)
            create(:wiki_page)
            @forum = create(:forum_post, creator: @user, topic: build(:forum_topic, creator: @user))
          end
          as(@other_user) do
            @other_post = create(:post, rating: "e", uploader: @other_user)
            create(:post_appeal, creator: @other_user)
            create(:comment, creator: @other_user, post: @other_post)
            create(:forum_post_vote, creator: @other_user, forum_post: @forum)
            create(:tag_alias, creator: @other_user)
            create(:tag_implication, creator: @other_user)
          end
          as(@mod_user) do
            create(:post_approval, user: @mod_user, post: @post)
            create(:user_feedback, user: @other_user, creator: @mod_user)
            create(:ban, user: @other_user, banner: @mod_user)
          end
        end

        should respond_to_search(has_artist_versions: "true").with { @user }
        should respond_to_search(has_wiki_page_versions: "true").with { @user }
        should respond_to_search(has_forum_topics: "true").with { @user }
        should respond_to_search(has_forum_posts: "true").with { @user }
        should respond_to_search(has_forum_post_votes: "true").with { @other_user }
        should respond_to_search(has_feedback: "true").with { @other_user }
        should respond_to_search(has_tag_aliases: "true").with { @other_user }
        should respond_to_search(has_tag_implications: "true").with { @other_user }
        should respond_to_search(has_bans: "true").with { @other_user }
        should respond_to_search(has_artist_commentary_versions: "true").with { @user }
        should respond_to_search(has_comments: "true").with { @other_user }
        should respond_to_search(has_note_versions: "true").with { @user }
        should respond_to_search(has_post_appeals: "true").with { @other_user }
        should respond_to_search(has_post_approvals: "true").with { @mod_user }
        should respond_to_search(has_posts: "true").with { [@uploader, @other_user] }
        should respond_to_search(posts_tags_match: "touhou").with { @uploader }
        should respond_to_search(posts: { rating: "e" }).with { @other_user }
        should respond_to_search(inviter: { name: -> { @mod_user.name }}).with { @other_user }

        context "a user with private forum posts" do
          setup do
            as(@user) do
              @private_post = create(:forum_post, body: "private", creator: @user, topic: create(:mod_up_forum_topic))
              @public_post = create(:forum_post, body: "public", creator: @user)
            end
          end

          # should ignore the existence of private forum posts the current user doesn't have access to.
          should respond_to_search(forum_posts: { body: "private" }).with { [] }
          should respond_to_search(forum_posts: { body: "public" }).with { [@user] }
        end
      end

      should "find a user by a past name that nobody else uses now" do
        renamed = create(:builder_user, name: "foo_old")
        travel_to(2.years.ago) { create(:user_name_change_request, user: renamed, original_name: "foo_old", desired_name: "bar_new") }

        get_auth users_path(format: :json), create(:user), params: { search: { name_or_past_name_matches: "foo_old", level: renamed.level }}

        assert_response :success
        assert_equal([renamed.id], response.parsed_body.pluck("id"))
      end

      should "not find uninvited users by the name of a missing inviter" do
        inviter = create(:admin_user)
        invited = create(:user, inviter: inviter)

        get users_path(search: { inviter_name: inviter.name }), as: :json
        assert_equal([invited.id], response.parsed_body.pluck("id"))

        get users_path(search: { inviter_name: "does_not_exist" }), as: :json
        assert_response :success
        assert_equal([], response.parsed_body)
      end
    end

    context "the user tooltip" do
      should "show negative feedback when the user has no positive feedback" do
        create(:user_feedback, user: @user, category: "negative")
        get user_path(@user, variant: "tooltip")
        assert_response :success
        assert_select ".user-tooltip-badge-negative-feedback", text: "1"
        assert_select ".user-tooltip-badge-positive-feedback", count: 0

        create_list(:user_feedback, 2, user: @user, category: "positive")
        get user_path(@user, variant: "tooltip")
        assert_response :success
        assert_select ".user-tooltip-badge-positive-feedback", text: "2"
        assert_select ".user-tooltip-badge-negative-feedback", count: 0
      end

      should "link to the user's other names for users who can see them" do
        name_change = create(:user_name_change_request, user: @user)
        get_auth user_path(name_change.user, variant: "tooltip"), create(:moderator_user)

        assert_response :success
        assert_select "a[href='#{user_name_change_requests_path(search: { user_id: @user.id })}']", text: "1 other name"
      end
    end

    context "#deactivate action" do
      should "render /users/:id/deactivate for the current user" do
        get_auth deactivate_user_path(@user), @user, reauthenticate: true

        assert_response :success
        assert_select "form[action='#{user_path(@user)}'] input[type=password]"
      end

      should "only mention private favorites to users who have them" do
        get_auth deactivate_user_path(@user), @user, reauthenticate: true
        assert_response :success
        assert_select "li", text: "Delete your private favorites and upvotes.", count: 0

        @user.update!(level: User::Levels::GOLD, enable_private_favorites: true)
        get_auth deactivate_user_path(@user), @user, reauthenticate: true
        assert_response :success
        assert_select "li", text: "Delete your private favorites and upvotes."
      end

      should "render /users/:id/deactivate for a superadmin" do
        get_auth deactivate_user_path(@user), create(:superadmin), reauthenticate: true

        assert_response :success
        assert_select "h1", text: "Deactivate Account: #{@user.pretty_name}"
        assert_select "form[action='#{user_path(@user)}'] input[type=submit]"
        assert_select "form[action='#{user_path(@user)}'] input[type=password]", count: 0
      end

      should "not render /users/:id/deactivate for a different user" do
        get_auth deactivate_user_path(@user), create(:user), reauthenticate: true
        assert_response 403
      end

      should "render /users/deactivate for a logged-in user" do
        get_auth deactivate_users_path, @user, reauthenticate: true

        assert_response :success
        assert_select "form[action='#{user_path(@user)}'] input[type=password]"
      end

      should "not render /users/deactivate for a logged-out user" do
        get deactivate_users_path
        assert_response 403
      end

      should "redirect /maintenance/user/deletion to /users/deactivate" do
        get "/maintenance/user/deletion"
        assert_redirected_to deactivate_users_path
      end

      should "redirect to the confirm password page if the user hasn't recently authenticated" do
        login_as(@user)
        travel_to 2.hours.from_now do
          get deactivate_user_path(@user)
        end

        assert_redirected_to confirm_password_session_path(url: deactivate_user_path(@user))
      end

      should "return 400 for an id param that is an array or hash" do
        get_auth deactivate_users_path(id: [@user.id]), @user, reauthenticate: true
        assert_response 400

        get_auth deactivate_users_path(id: { a: @user.id }), @user, reauthenticate: true
        assert_response 400
      end
    end

    context "#destroy action" do
      should "not delete the user if they haven't recently authenticated" do
        delete_auth user_path(@user), @user, params: { user: { password: "password" }}

        assert_redirected_to confirm_password_session_path(url: user_path(@user))
        assert_equal(false, @user.reload.is_deleted?)
      end

      should "not delete a user with 2FA if they haven't recently authenticated" do
        @user = create(:user_with_2fa)
        delete_auth user_path(@user), @user, params: { user: { password: @user.password }}

        assert_redirected_to confirm_password_session_path(url: user_path(@user))
        assert_equal(false, @user.reload.is_deleted?)
      end

      should "delete a user with 2FA if they have recently authenticated" do
        @user = create(:user_with_2fa)
        delete_auth user_path(@user), @user, params: { user: { password: @user.password }}, reauthenticate: true

        assert_redirected_to posts_path
        assert_equal(true, @user.reload.is_deleted?)
      end

      should "delete the user when given the correct password" do
        delete_auth user_path(@user), @user, params: { user: { password: "password" }}, reauthenticate: true

        assert_redirected_to posts_path
        assert_equal('"cache"', response.headers["Clear-Site-Data"])
        assert_equal("no-store", response.headers["Cache-Control"])
        assert_equal(true, @user.reload.is_deleted?)
        assert_equal("Account deactivated", flash[:notice])
        assert_nil(session[:user_id])
        assert_nil(session[:login_id])
        assert_nil(session[:last_authenticated_at])
        assert_equal(true, @user.user_events.user_deletion.exists?(login_session_id: @user.login_sessions.last.login_id))
        assert_equal(false, @user.mod_actions.user_delete.exists?)
      end

      should "not delete the user when given an incorrect password" do
        delete_auth user_path(@user), @user, params: { user: { password: "hunter2" }}, reauthenticate: true

        assert_redirected_to deactivate_user_path(@user)
        assert_equal(false, @user.reload.is_deleted?)
        assert_equal("Password is incorrect", flash[:notice])
        assert_equal(@user.id, session[:user_id])
        assert_equal(@user.login_sessions.last.login_id, session[:login_id])
        assert_equal(false, @user.user_events.user_deletion.exists?)
      end

      should "allow a superadmin to delete other users" do
        delete_auth user_path(@user), create(:superadmin), reauthenticate: true

        assert_redirected_to posts_path
        assert_nil(response.headers["Clear-Site-Data"])
        assert_equal("no-store", response.headers["Cache-Control"])
        assert_equal(true, @user.reload.is_deleted?)
        assert_equal("Account deactivated", flash[:notice])
        assert_not_nil(session[:user_id])
        assert_not_nil(session[:login_id])
        assert_not_nil(session[:last_authenticated_at])
        assert_equal(false, @user.user_events.user_deletion.exists?)
        assert_equal(true, @user.mod_actions.user_delete.exists?)
      end

      should "not allow users to delete other users" do
        delete_auth user_path(@user), create(:user), params: { user: { password: "password" }}, reauthenticate: true

        assert_response 403
      end

      should "not allow logged-out users to delete other users" do
        delete user_path(@user), params: { user: { password: "password" }}

        assert_response 403
      end

      should "rate limit deactivation password attempts per account" do
        login_as(@user, reauthenticate: true)
        Danbooru.config.stubs(:rate_limits_enabled?).returns(true)
        freeze_time

        responses = 10.times.map do |n|
          delete user_path(@user), params: { user: { password: "wrong#{n}" }}, headers: { REMOTE_ADDR: "1.2.#{n}.1" }
          response.status
        end

        assert_equal([302] * 10, responses)

        delete user_path(@user), params: { user: { password: "password" }}, headers: { REMOTE_ADDR: "1.2.10.1" }
        assert_response 429
        assert_equal(false, @user.reload.is_deleted?)

        travel 10.minutes
        delete user_path(@user), params: { user: { password: "password" }}, headers: { REMOTE_ADDR: "1.2.11.1" }
        assert_redirected_to posts_path
        assert_equal(true, @user.reload.is_deleted?)
      end

      should "rate limit superadmins deactivating other accounts separately from their own" do
        superadmin = create(:superadmin)
        login_as(superadmin, reauthenticate: true)
        Danbooru.config.stubs(:rate_limits_enabled?).returns(true)
        freeze_time
        create(:rate_limit, action: "users:destroy", key: superadmin.cache_key, points: 0)

        delete user_path(superadmin), params: { user: { password: "wrong" }}
        assert_response 429

        delete user_path(@user)
        assert_redirected_to posts_path
        assert_rate_limit("users:destroy:other", per_minute: 0.2, burst: 20)
        assert_equal(true, @user.reload.is_deleted?)
      end

      should "keep post scores, favorite counts, and the unread dmail count right" do
        user = create(:gold_user, enable_private_favorites: true)
        favorited = create(:post)
        downvoted = create(:post)
        comment = create(:comment, post: favorited, creator: @user)
        create(:favorite, post: favorited, user: user)
        create(:post_vote, post: downvoted, user: user, score: -1)
        create(:post_vote, post: favorited, user: @user, score: 1)
        create(:comment_vote, comment: comment, user: user, score: 1)
        create(:dmail, owner: user, to: user, from: @user)
        assert_equal([2, 2, 0, 1], favorited.reload.slice(:score, :up_score, :down_score, :fav_count).values)
        assert_equal([-1, 0, -1, 0], downvoted.reload.slice(:score, :up_score, :down_score, :fav_count).values)

        delete_auth user_path(user), user, params: { user: { password: "password" }}, reauthenticate: true
        perform_enqueued_jobs

        assert_equal(true, user.reload.is_deleted?)
        assert_equal([1, 1, 0, 0], favorited.reload.slice(:score, :up_score, :down_score, :fav_count).values)
        assert_equal([0, 0, 0, 0], downvoted.reload.slice(:score, :up_score, :down_score, :fav_count).values)
        assert_equal(comment.votes.active.sum(:score), comment.reload.score)
        assert_equal(0, user.favorite_count)
        assert_equal(user.dmails.active.unread.count, user.unread_dmail_count)
      end
    end

    context "custom_style action" do
      should "render" do
        @user.update!(custom_style: "span { color: red; }")
        get_auth custom_style_users_path(format: "css"), @user
        assert_response :success
        assert_equal("span { color: red; }", response.body.strip)
        assert_equal("max-age=#{10.years.to_i}, private", response.headers["Cache-Control"])
      end

      should "render nothing for users without custom CSS" do
        get custom_style_users_path(format: "css")

        assert_response :success
        assert_equal("", response.body.strip)
      end

      should "let approvers without 2FA load their custom CSS" do
        Danbooru.config.stubs(:require_2fa_for_approvers?).returns(true)
        get_auth custom_style_users_path(format: "css"), create(:approver_user, custom_style: "span { color: red; }")

        assert_response :success
      end

      should "be linked unless the css param is false" do
        @user.update!(custom_style: "span { color: red; }")

        get_auth "#{posts_path}?css", @user
        assert_response :success
        assert_select "link[href^='/users/custom_style.css']"

        get_auth posts_path(css: "false"), @user
        assert_response :success
        assert_select "link[href^='/users/custom_style.css']", count: 0
      end
    end

    context "show action" do
      setup do
        # flesh out profile to get more test coverage of user presenter.
        @user = create(:approver, created_at: 2.weeks.ago)
        as(@user) do
          create(:saved_search, user: @user)
          post = create(:post, uploader: @user, tag_string: "fav:#{@user.name}")
          post2 = create(:post)

          create(:comment, creator: @user, post: post)
          create(:comment, creator: @user, post: post)
          create(:comment, creator: @user, post: post2, is_deleted: true)
        end
      end

      should "render" do
        get user_path(@user)
        assert_response :success
        assert_equal("no-store", response.headers["Cache-Control"])
      end

      should "redirect /user/show/:id to the user" do
        get "/user/show/#{@user.id}"
        assert_redirected_to user_path(@user)
      end

      should "show who promoted the user" do
        promoter = create(:moderator_user)
        user = create(:contributor_user, inviter: promoter)
        get user_path(user)

        assert_response :success
        assert_select ".user-statistics a[href='#{user_path(promoter)}']", text: promoter.name
      end

      should "show the ban reason of a banned user" do
        ban = create(:ban, reason: "spamming")
        get user_path(ban.user)

        assert_response :success
        assert_select ".user-statistics", text: /spamming\s+\(banned 7 days\)/
      end

      should "ignore array and hash show_votes and save_data params" do
        cookies[:post_preview_show_votes] = "true"

        get user_path(@user), params: { show_votes: ["false"], save_data: ["true"] }
        assert_response :success
        assert_select ".post-preview-score"
        assert_select "body[data-current-user-save-data=?]", "false"

        get user_path(@user), params: { show_votes: { a: "false" }, save_data: { a: "true" }}
        assert_response :success
        assert_select ".post-preview-score"
        assert_select "body[data-current-user-save-data=?]", "false"
      end

      should "only show the favorite count of users with private favorites to the user themselves and admins" do
        private_user = create(:gold_user, enable_private_favorites: true, favorite_count: 777)

        get user_path(private_user)
        assert_response :success
        assert_select "a", text: "777", count: 0

        get user_path(private_user, variant: "tooltip")
        assert_response :success
        assert_select ".user-tooltip-stat-value", text: "777", count: 0
        assert_select ".user-tooltip-stat-value", text: "?", count: 1

        get_auth user_path(private_user), create(:gold_user)
        assert_response :success
        assert_select "a", text: "777", count: 0

        [private_user, create(:admin_user)].each do |user|
          get_auth user_path(private_user), user
          assert_response :success
          assert_select "a", text: "777", count: 1

          get_auth user_path(private_user, variant: "tooltip"), user
          assert_response :success
          assert_select ".user-tooltip-stat-value", text: "777", count: 1
        end
      end

      should "say the search timed out instead of 'No posts found' when the uploads search times out" do
        PostQuery.any_instance.stubs(:paginated_posts).raises(ActiveRecord::QueryCanceled)
        get user_path(@user)

        assert_response :success
        assert_select ".user-uploads", text: /The search timed out/
        assert_select ".user-uploads", text: /No posts found/, count: 0
      end

      should "show the log out link only on the user's own profile" do
        get_auth user_path(@user), @user
        assert_response :success
        assert_select "a#subnav-log-out[data-confirm]", count: 1

        get_auth user_path(@user), create(:user)
        assert_response :success
        assert_select "#subnav-log-out", count: 0
      end

      should "show hidden attributes to the user themselves" do
        get_auth user_path(@user), @user, as: :json

        assert_response :success
        assert_not_nil(response.parsed_body["last_logged_in_at"])
      end

      should "not show secret attributes to the user themselves" do
        @user = create(:user, :with_2fa)
        get_auth user_path(@user), @user, as: :json

        assert_response :success
        assert_equal(false, response.parsed_body.key?("bcrypt_password_hash"))
        assert_equal(false, response.parsed_body.key?("totp_secret"))
        assert_equal(false, response.parsed_body.key?("backup_codes"))
      end

      should "not show last IPs to staff in the API" do
        admin = create(:admin_user)
        user = create(:user, last_ip_addr: "1.2.3.4")
        post = create(:post, uploader: user)

        get_auth user_path(user), admin, as: :json
        assert_response :success
        assert_equal(false, response.parsed_body.key?("last_ip_addr"))

        get_auth users_path(search: { id: user.id }, only: "id,last_ip_addr"), admin, as: :json
        assert_response :success
        assert_equal([{ "id" => user.id }], response.parsed_body)

        get_auth post_path(post, only: "id,uploader[id,last_ip_addr]"), admin, as: :json
        assert_response :success
        assert_equal({ "id" => post.id, "uploader" => { "id" => user.id }}, response.parsed_body)
      end

      should "show the last IP of lower-level users to mods on the profile page" do
        user = create(:user, last_ip_addr: "1.2.3.4")
        get_auth user_path(user), create(:mod_user)

        assert_response :success
        assert_select "a[href='#{ip_address_path("1.2.3.4")}']", text: "1.2.3.4"
      end

      should "not show the last IP of a superadmin to admins" do
        superadmin = create(:superadmin_user, last_ip_addr: "1.2.3.4")
        get_auth user_path(superadmin), create(:admin_user)

        assert_response :success
        assert_no_match(/1\.2\.3\.4/, response.body)
      end

      should "not show the last IP of users of the same or higher level to mods" do
        [create(:mod_user, last_ip_addr: "1.2.3.4"), create(:admin_user, last_ip_addr: "1.2.3.4")].each do |user|
          get_auth user_path(user), create(:mod_user)
          assert_response :success
          assert_no_match(/1\.2\.3\.4/, response.body)

          get_auth users_path(search: { id: user.id }), create(:mod_user)
          assert_response :success
          assert_no_match(/1\.2\.3\.4/, response.body)
        end
      end

      should "show the flag_count only to the user themselves and to mods" do
        user = create(:user)
        create(:post_flag, creator: user)

        get user_path(user), as: :json
        assert_response :success
        assert_equal(false, response.parsed_body.key?("flag_count"))

        get_auth user_path(user), user, as: :json
        assert_response :success
        assert_equal(1, response.parsed_body["flag_count"])

        get_auth user_path(user), create(:mod_user), as: :json
        assert_response :success
        assert_equal(1, response.parsed_body["flag_count"])

        get_auth user_path(user), create(:user), as: :json
        assert_response :success
        assert_equal(false, response.parsed_body.key?("flag_count"))
        assert_equal(0, response.parsed_body["appeal_count"])

        get_auth user_path(user, only: "id,flag_count"), create(:user), as: :json
        assert_response :success
        assert_equal(false, response.parsed_body.key?("flag_count"))
      end

      should "not show hidden attributes to others" do
        @another = create(:user)

        get_auth user_path(@another), @user, as: :json

        assert_response :success
        assert_nil(response.parsed_body["last_logged_in_at"])
        assert_nil(response.parsed_body["last_ip_addr"])
        assert_nil(response.parsed_body["totp_secret"])
      end

      should "not count deleted feedback" do
        create(:user_feedback, user: @user, category: "negative")
        create(:user_feedback, user: @user, category: "negative", is_deleted: true)

        get user_path(@user), as: :json

        assert_response :success
        assert_equal(1, response.parsed_body["negative_feedback_count"])
      end

      should "count private favorite groups only for the user themselves" do
        user = create(:gold_user)
        create(:favorite_group, creator: user, is_public: true)
        create(:favorite_group, creator: user, is_public: false)

        get user_path(user), as: :json
        assert_equal(1, response.parsed_body["favorite_group_count"])

        get_auth user_path(user), user, as: :json
        assert_equal(2, response.parsed_body["favorite_group_count"])
      end

      should "show only the amount of visible commented posts to a normal user" do
        get user_path(@user)

        assert_response :success
        assert_select "#comment-count", count: 1, text: "2"
        assert_select "#commented-posts-count", count: 1, text: "1"
      end

      should "show the full amount of commented posts to an admin" do
        get_auth user_path(@user), create(:admin)

        assert_response :success
        assert_select "#comment-count", count: 1, text: "3"
        assert_select "#commented-posts-count", count: 1, text: "2"
      end

      context "for a user with private and deleted forum posts" do
        setup do
          @mod = create(:moderator)
          as(@mod) do
            create(:forum_post, creator: @mod)
            create(:forum_post, creator: @mod, is_deleted: true)
            create(:forum_post, creator: @mod, topic: create(:mod_up_forum_topic, creator: @mod))
          end
        end

        should "only count visible forum posts for a normal user" do
          get user_path(@mod, format: :json)

          assert_response :success
          assert_equal(1, response.parsed_body["forum_post_count"])
        end

        should "count all forum posts for a moderator" do
          get_auth user_path(@mod, format: :json), create(:moderator)

          assert_response :success
          assert_equal(3, response.parsed_body["forum_post_count"])
        end
      end

      should "strip '?' from attributes" do
        get_auth user_path(@user), @user, params: { format: :xml }
        xml = Hash.from_xml(response.body)

        assert_response :success
        assert_equal(false, xml["user"]["enable_safe_mode"])
      end

      context "for a user with an email address" do
        setup do
          @user = create(:user)
          create(:email_address, user: @user)
        end

        should "not show the email address to the user themselves" do
          get_auth user_path(@user), @user

          assert_response :success
          assert_select ".user-email-address", count: 0
        end

        should "show the email address to mods" do
          get_auth user_path(@user), create(:moderator_user)

          assert_response :success
          assert_select ".user-email-address", count: 1
        end

        should "not show the email address to other users" do
          get_auth user_path(@user), create(:user)

          assert_response :success
          assert_select ".user-email-address", count: 0
        end
      end

      context "for a tooltip" do
        setup do
          @banned = create(:banned_user)
          @admin = create(:admin_user)
          @member = create(:user)
          @feedback = create(:user_feedback, user: @member, category: :positive)
        end

        should "render for an XHR request" do
          get user_path(@member, variant: "tooltip"), headers: { "Accept" => "*/*" }, xhr: true

          assert_response :success
          assert_select ".user-tooltip-name", text: @member.pretty_name
          assert_select "#page", count: 0
        end

        should "render for a banned user" do
          get_auth user_path(@banned, variant: "tooltip"), @user

          assert_response :success
          assert_select ".user-tooltip-badge-banned", text: "Banned"
        end

        should "render for a member" do
          get_auth user_path(@member, variant: "tooltip"), @user
          assert_response :success
          assert_select ".user-tooltip-badge-member", text: "Member"
          assert_select ".user-tooltip-badge-positive-feedback", text: "1"
          assert_select "a[href='#{edit_admin_user_path(@member)}']", count: 0

          get_auth user_path(@member, variant: "tooltip"), @admin
          assert_response :success
          assert_select "a[href='#{edit_admin_user_path(@member)}']", text: "Edit User"
        end

        should "render for an admin" do
          get_auth user_path(@admin, variant: "tooltip"), @user

          assert_response :success
          assert_select ".user-tooltip-badge-admin", text: "Admin"
        end
      end

      should "render for a deactivated user" do
        user = create(:user, name: "old_name", email_address: build(:email_address))
        admin = create(:admin_user)
        UserDeletion.new(user: user, deleter: admin).delete!(validate: false)
        perform_enqueued_jobs(only: DeleteUserJob)
        assert_nil(user.reload.last_logged_in_at)
        assert_nil(user.email_address)

        get_auth user_path(user), admin
        assert_response :success
        assert_select "h1", text: "user #{user.id}"
        assert_select "tr", text: /Last Seen\s+unknown/
        assert_select "tr", text: /Previous Names\s+old_name/
      end
    end

    context "profile action" do
      should "render the current user's profile" do
        get_auth profile_path, @user

        assert_response :success
        assert_equal("no-store", response.headers["Cache-Control"])
        assert_select "#page h1", @user.name
      end

      should "render the current users's profile in json" do
        get_auth profile_path, @user, as: :json
        assert_response :success

        assert_equal(@user.comments.count, response.parsed_body["comment_count"])
      end

      should "redirect anonymous users to the sign in page" do
        get profile_path
        assert_redirected_to login_path(url: "/profile")
      end

      should "redirect `Accept: */*` requests to the sign in page" do
        get profile_path, headers: { Accept: "*/*" }
        assert_redirected_to login_path(url: "/profile")
      end

      should "return success for anonymous api calls" do
        get profile_path(format: :json)

        assert_response :success
        assert_nil(response.parsed_body["id"])
        assert_equal(User::Levels::ANONYMOUS, response.parsed_body["level"])
      end
    end

    context "new action" do
      should "show the signup form" do
        get new_user_path

        assert_response :success
        assert_select "input[name='user[name]']"
        assert_select "input[type=password][name='user[password]']"
        assert_select "input[type=password][name='user[password_confirmation]']"
      end

      should "show a message instead of the signup form when signups are disabled" do
        Danbooru.config.stubs(:signups_enabled?).returns(false)

        get new_user_path

        assert_response :success
        assert_select "#signup-form", count: 0
        assert_select "#a-new p", text: "Signups are currently disabled."
      end

      should "return 400 for a user param that isn't a hash" do
        get new_user_path, params: { user: ["x"] }
        assert_response 400
      end

      should "not pass javascript: URLs to the signup form" do
        get new_user_path(url: "javascript://www.example.com/%0Aalert(1)")

        assert_response :success
        assert_select "input[name='user[url]'][value='#{root_path}']"
      end

      should "not pass URLs with control characters to the signup form" do
        get new_user_path(url: "/\t/example.com")

        assert_response :success
        assert_select "input[name='user[url]'][value='#{root_path}']"
      end

      should "fail for a logged in user" do
        get_auth new_user_path, @user
        assert_response 403
      end

      should "render when captchas are enabled" do
        Danbooru.config.stubs(:captcha_site_key).returns("1x00000000000000000000AA")
        Danbooru.config.stubs(:captcha_secret_key).returns("1x0000000000000000000000000000000AA")

        get new_user_path
        assert_response :success
        assert_select ".cf-turnstile[data-sitekey='1x00000000000000000000AA']"
      end
    end

    context "create action" do
      should "not create a user when signups are disabled" do
        Danbooru.config.stubs(:signups_enabled?).returns(false)

        assert_no_difference("User.count") do
          post users_path, params: { user: { name: "xxx", password: "xxxxxxx1", password_confirmation: "xxxxxxx1" }}
          assert_response 403
        end
      end

      should "not create a user with a password that was in a data breach" do
        Danbooru.config.stubs(:pwned_passwords_enabled?).returns(true)

        assert_no_difference("User.count") do
          post users_path, params: { user: { name: "xxx", password: "password", password_confirmation: "password" }}
        end

        assert_response :success
        assert_match(/Password has appeared in a data breach/, response.body)
      end

      should "create a user if the data breach check fails" do
        Danbooru.config.stubs(:pwned_passwords_enabled?).returns(true)
        stub_request(:get, "https://api.pwnedpasswords.com/range/5BAA6").to_timeout

        assert_difference("User.count", 1) do
          post users_path, params: { user: { name: "xxx", password: "password", password_confirmation: "password" }}
        end

        assert_redirected_to User.last
      end

      should "return an error instead of 500 for missing or invalid user params" do
        assert_no_difference("User.count") do
          post users_path, as: :json
          assert_response 422
        end

        post users_path, params: { user: { name: "xxx", password: "xxxxxxx1", password_confirmation: "xxxxxxx1", email_address: "x" }}, as: :json
        assert_response 201
        assert_nil(User.find_by_name("xxx").email_address)
      end

      should "not create a user when the password confirmation is missing" do
        assert_no_difference("User.count") do
          post users_path, params: { user: { name: "xxx", password: "xxxxxxx1" }}
          assert_response :success
          assert_select "link[rel=canonical][href=?]", users_url
        end
      end

      should "create a user" do
        freeze_time
        post users_path, params: { user: { name: "xxx", password: "xxxxxxx1", password_confirmation: "xxxxxxx1" }}

        assert_redirected_to User.last
        assert_equal("xxx", User.last.name)
        assert_equal(User::Levels::MEMBER, User.last.level)
        assert_equal(true, User.last.authenticate_password("xxxxxxx1"))
        assert_nil(User.last.email_address)
        assert_equal(true, User.last.user_events.user_creation.exists?(login_session_id: User.last.login_sessions.last.login_id))
        assert_no_enqueued_jobs

        assert_equal(User.last.id, session[:user_id])
        assert_nil(session[:last_authenticated_at])
        assert_equal(User.last.login_sessions.last.login_id, session[:login_id])
        assert_equal(Time.now.utc.inspect, User.last.last_logged_in_at.utc.inspect)
        assert_equal("127.0.0.1", User.last.last_ip_addr.to_s)
      end

      should "not redirect to javascript: URLs" do
        post users_path, params: { user: { name: "xxx", password: "xxxxxxx1", password_confirmation: "xxxxxxx1", url: "javascript://www.example.com/%0Aalert(1)" }}
        assert_redirected_to User.last
      end

      should "create a user with a valid email" do
        freeze_time
        post users_path, params: { user: { name: "xxx", password: "xxxxxxx1", password_confirmation: "xxxxxxx1", email_address: { address: "webmaster@danbooru.donmai.us" }}}

        assert_redirected_to User.last
        assert_equal("xxx", User.last.name)
        assert_equal(true, User.last.authenticate_password("xxxxxxx1"))
        assert_equal("webmaster@danbooru.donmai.us", User.last.email_address.address)
        assert_equal(false, User.last.email_address.is_verified?)
        assert_equal(true, User.last.user_events.user_creation.exists?(login_session_id: User.last.login_sessions.last.login_id))
        assert_equal(false, User.last.user_events.email_change.exists?)
        assert_equal(false, ModAction.email_address_update.exists?)

        assert_enqueued_with(job: MailDeliveryJob, args: ->(args) { args[0..1] == %w[UserMailer welcome_user] })
        perform_enqueued_jobs
        assert_performed_jobs(1, only: MailDeliveryJob)

        assert_equal(User.last.id, session[:user_id])
        assert_nil(session[:last_authenticated_at])
        assert_equal(User.last.login_sessions.last.login_id, session[:login_id])
        assert_equal(Time.now.utc.inspect, User.last.last_logged_in_at.utc.inspect)
        assert_equal("127.0.0.1", User.last.last_ip_addr.to_s)
      end

      should "redirect to the given URL after creating a user" do
        post users_path, params: { user: { name: "xxx", password: "xxxxxxx1", password_confirmation: "xxxxxxx1" }, url: comments_path }
        assert_redirected_to comments_url
      end

      should "not redirect to an offsite URL after creating a user" do
        post users_path, params: { user: { name: "xxx", password: "xxxxxxx1", password_confirmation: "xxxxxxx1" }, url: "https://evil.com" }
        assert_redirected_to User.last
      end

      should "not create a user with an invalid name" do
        assert_no_difference("User.count") do
          post users_path, params: { user: { name: "x" * 100, password: "xxxxxxx1", password_confirmation: "xxxxxxx1" }}

          assert_response :success
          assert_nil(session[:user_id])
          assert_nil(session[:login_id])
          assert_nil(session[:last_authenticated_at])
          assert_no_enqueued_jobs
        end
      end

      should "not create a user with an invalid password" do
        assert_no_difference("User.count") do
          post users_path, params: { user: { name: "xxx", password: "x", password_confirmation: "x" }}

          assert_response :success
          assert_nil(session[:user_id])
          assert_nil(session[:login_id])
          assert_nil(session[:last_authenticated_at])
          assert_no_enqueued_jobs
        end
      end

      should "not create a user with a mismatched password" do
        assert_no_difference("User.count") do
          post users_path, params: { user: { name: "xxx", password: "xxxxxxx1", password_confirmation: "xxxxx2" }}

          assert_response :success
          assert_nil(session[:user_id])
          assert_nil(session[:login_id])
          assert_nil(session[:last_authenticated_at])
          assert_no_enqueued_jobs
        end
      end

      should "keep the name, email address, and return URL when the passwords don't match" do
        assert_no_difference(["User.count", "EmailAddress.count"]) do
          post users_path, params: { user: { name: "xxx", password: "xxxxxxx1", password_confirmation: "xxxxx2", email_address: { address: "somebody@example.com" }, url: "/posts/1" }}
        end

        assert_response :success
        assert_select "#signup-form input[name='user[name]'][value='xxx']"
        assert_select "#signup-form input[name='user[email_address][address]'][value='somebody@example.com']"
        assert_select "#signup-form input[name='user[url]'][value='/posts/1']"
        assert_select "#signup-form .notice-error", text: /Passwords don't match/
      end

      should "not create a user with an invalid email" do
        assert_no_difference(["User.count", "EmailAddress.count"]) do
          post users_path, params: { user: { name: "xxx", password: "xxxxxxx1", password_confirmation: "xxxxxxx1", email_address: { address: "test" }}}

          assert_response :success
          assert_nil(session[:user_id])
          assert_nil(session[:login_id])
          assert_nil(session[:last_authenticated_at])
          assert_no_enqueued_jobs
        end
      end

      should "not create a user with an undeliverable email address" do
        assert_no_difference(["User.count", "EmailAddress.count"]) do
          post users_path, params: { user: { name: "xxx", password: "xxxxxxx1", password_confirmation: "xxxxxxx1", email_address: { address: "nobody@nothing.donmai.us" }}}

          assert_response :success
          assert_nil(session[:user_id])
          assert_nil(session[:login_id])
          assert_nil(session[:last_authenticated_at])
          assert_no_enqueued_jobs
        end
      end

      should "not allow logged-in users to create new accounts" do
        assert_no_difference("User.count") do
          post_auth users_path, @user, params: { user: { name: "xxx", password: "xxxxxxx1", password_confirmation: "xxxxxxx1" }}

          assert_response 403
        end
      end

      context "when new users are Restricted by default" do
        setup do
          Danbooru.config.stubs(:new_user_level).returns("Restricted")
        end

        should "create a Restricted user who can verify their email to become a Member" do
          post users_path, params: { user: { name: "xxx", password: "xxxxxxx1", password_confirmation: "xxxxxxx1", email_address: { address: "webmaster@danbooru.donmai.us" }}}

          user = User.last
          assert_redirected_to user
          assert_equal("xxx", user.name)
          assert_equal(User::Levels::RESTRICTED, user.level)

          user.email_address.update!(address: "test@gmail.com")
          get verify_user_email_path(user, email_verification_key: user.email_address.verification_key)
          assert_equal(User::Levels::MEMBER, user.reload.level)
        end

        should "not tell the user that they signed up from a proxy" do
          post users_path, params: { user: { name: "xxx", password: "xxxxxxx1", password_confirmation: "xxxxxxx1", email_address: { address: "webmaster@danbooru.donmai.us" }}}
          user = User.last

          get user_path(user)
          assert_select "#verify-account-notice", text: /You must verify your account/
          assert_select "#verify-account-notice", text: /proxy/, count: 0

          get verify_user_email_path(user)
          assert_select "#a-verify", text: /Your account is restricted/
          assert_select "#a-verify", text: /proxy/, count: 0
        end

        should "not tell the user to verify their account if self-verification is disabled" do
          Danbooru.config.stubs(:self_verification_enabled?).returns(false)
          post users_path, params: { user: { name: "xxx", password: "xxxxxxx1", password_confirmation: "xxxxxxx1", email_address: { address: "webmaster@danbooru.donmai.us" }}}
          user = User.last

          get user_path(user)
          assert_select "#verify-account-notice", text: /A moderator must approve your account/
          assert_select "#verify-account-notice a[href=?]", verify_user_email_path(user), count: 0
        end
      end

      context "with a dummy captcha key" do
        should "not create a user if the captcha response is invalid" do
          # https://developers.cloudflare.com/turnstile/reference/testing/#dummy-sitekeys-and-secret-keys
          Danbooru.config.stubs(:captcha_site_key).returns("3x00000000000000000000FF") # forces an interactive challenge
          Danbooru.config.stubs(:captcha_secret_key).returns("2x0000000000000000000000000000000AA") # always fails

          assert_no_difference(["User.count"]) do
            post users_path, params: { "user": { name: "xxx", password: "xxxxxxx1", password_confirmation: "xxxxxxx1" }, "cf-turnstile-response": "blah" }

            assert_response 401
          end
        end

        should "create a user if the captcha response is valid" do
          Danbooru.config.stubs(:captcha_site_key).returns("3x00000000000000000000FF") # forces an interactive challenge
          Danbooru.config.stubs(:captcha_secret_key).returns("1x0000000000000000000000000000000AA") # always passes

          post users_path, params: { "user": { name: "xxx", password: "xxxxxxx1", password_confirmation: "xxxxxxx1" }, "cf-turnstile-response": "blah" }

          assert_redirected_to User.last
          assert_equal("xxx", User.last.name)
          assert_equal(User.last.id, session[:user_id])
          assert_equal(User.last.login_sessions.last.login_id, session[:login_id])
        end

        should "not create a user if the captcha response is missing" do
          Danbooru.config.stubs(:captcha_site_key).returns("3x00000000000000000000FF") # forces an interactive challenge
          Danbooru.config.stubs(:captcha_secret_key).returns("1x0000000000000000000000000000000AA") # always passes

          assert_no_difference(["User.count"]) do
            post users_path, params: { user: { name: "xxx", password: "xxxxxxx1", password_confirmation: "xxxxxxx1" }}

            assert_response 401
          end
        end
      end

      context "sockpuppet detection" do
        setup do
          @private_ip = "192.168.0.1"
          @valid_ip = "187.37.226.17" # a random valid, non-proxy public IP
          @valid_ipv6 = "2600:1700:6b0:a518::1"
          @proxy_ip = "51.15.128.1"
        end

        should "work for a public IPv6 address" do
          self.remote_addr = @valid_ipv6

          post users_path, params: { user: { name: "xxx", password: "xxxxxxx1", password_confirmation: "xxxxxxx1" }}

          assert_redirected_to User.last
          assert_equal(true, User.last.is_member?)
          assert_equal(false, User.last.is_restricted?)
          assert_equal(false, User.last.requires_verification)
          assert_equal(true, User.last.user_events.user_creation.exists?(login_session_id: User.last.login_sessions.last.login_id))
        end

        should "mark users signing up from a partial banned IP as restricted" do
          self.remote_addr = @valid_ip

          @ip_ban = create(:ip_ban, ip_addr: remote_addr, category: :partial)
          post users_path, params: { user: { name: "xxx", password: "xxxxxxx1", password_confirmation: "xxxxxxx1" }}

          assert_redirected_to User.last
          assert_equal(false, User.last.is_member?)
          assert_equal(true, User.last.is_restricted?)
          assert_equal(true, User.last.requires_verification)
          assert_equal(1, @ip_ban.reload.hit_count)
          assert(@ip_ban.last_hit_at > 1.minute.ago)
          assert_equal(true, User.last.user_events.user_creation.exists?(login_session_id: User.last.login_sessions.last.login_id))
        end

        context "with an IP intelligence provider" do
          setup do
            Danbooru.config.stubs(:ip_intelligence_provider).returns("ipregistry://ipregistry-key")
          end

          should "mark users signing up from proxies as restricted" do
            stub_request(:get, "https://api.ipregistry.co/#{@proxy_ip}").to_return_json(body: { connection: { type: "hosting" }, security: { is_vpn: false }})
            self.remote_addr = @proxy_ip

            post users_path, params: { user: { name: "xxx", password: "xxxxxxx1", password_confirmation: "xxxxxxx1" }}

            assert_redirected_to User.last
            assert_equal(false, User.last.is_member?)
            assert_equal(true, User.last.is_restricted?)
            assert_equal(true, User.last.requires_verification)
            assert_equal(true, User.last.user_events.user_creation.exists?(login_session_id: User.last.login_sessions.last.login_id))
          end

          should "not mark users signing up from non-proxies as restricted" do
            stub_request(:get, "https://api.ipregistry.co/#{@valid_ip}").to_return_json(body: { connection: { type: "isp" }, security: { is_vpn: false }})
            self.remote_addr = @valid_ip

            post users_path, params: { user: { name: "xxx", password: "xxxxxxx1", password_confirmation: "xxxxxxx1" }}

            assert_redirected_to User.last
            assert_equal(true, User.last.is_member?)
            assert_equal(false, User.last.is_restricted?)
            assert_equal(false, User.last.requires_verification)
            assert_equal(true, User.last.user_events.user_creation.exists?(login_session_id: User.last.login_sessions.last.login_id))
          end
        end

        should "mark accounts registered from an IPv4 address recently used by another login as restricted" do
          self.remote_addr = @valid_ip

          create(:user_event, created_at: 1.hour.ago, category: :login, ip_addr: @valid_ip)
          post users_path, params: { user: { name: "dupe", password: "xxxxxxx1", password_confirmation: "xxxxxxx1" }}

          assert_redirected_to User.last
          assert_equal(false, User.last.is_member?)
          assert_equal(true, User.last.is_restricted?)
          assert_equal(true, User.last.requires_verification)
          assert_equal(true, User.last.user_events.user_creation.exists?(login_session_id: User.last.login_sessions.last.login_id))
        end

        should "mark accounts registered from an IPv4 address recently used by another account as restricted" do
          self.remote_addr = @valid_ip

          create(:user, last_logged_in_at: 1.hour.ago, last_ip_addr: @valid_ip)
          post users_path, params: { user: { name: "dupe", password: "xxxxxxx1", password_confirmation: "xxxxxxx1" }}

          assert_redirected_to User.last
          assert_equal(false, User.last.is_member?)
          assert_equal(true, User.last.is_restricted?)
          assert_equal(true, User.last.requires_verification)
          assert_equal(true, User.last.user_events.user_creation.exists?(login_session_id: User.last.login_sessions.last.login_id))
        end

        should "mark accounts registered using a session ID previously used by another account as restricted" do
          self.remote_addr = @valid_ip

          get new_user_path # create a session
          create(:user_event, category: :login, session_id: session[:session_id])

          post users_path, params: { user: { name: "dupe", password: "xxxxxxx1", password_confirmation: "xxxxxxx1" }}

          assert_redirected_to User.last
          assert_equal(false, User.last.is_member?)
          assert_equal(true, User.last.is_restricted?)
          assert_equal(true, User.last.requires_verification)
          assert_equal(true, User.last.user_events.user_creation.exists?(login_session_id: User.last.login_sessions.last.login_id))
        end

        should "not mark accounts registered from an IP that another account used days ago as restricted" do
          self.remote_addr = @valid_ip

          create(:user, last_logged_in_at: 2.days.ago, last_ip_addr: @valid_ip)
          create(:user_event, created_at: 2.days.ago, category: :login, ip_addr: @valid_ip)
          post users_path, params: { user: { name: "xxx", password: "xxxxxxx1", password_confirmation: "xxxxxxx1" }}

          assert_redirected_to User.last
          assert_equal(true, User.last.is_member?)
          assert_equal(false, User.last.requires_verification)
        end

        should "not mark accounts registered after a failed login to another account as restricted" do
          self.remote_addr = @valid_ip

          get new_user_path # create a session
          create(:user_event, category: :failed_login, session_id: session[:session_id])
          post users_path, params: { user: { name: "xxx", password: "xxxxxxx1", password_confirmation: "xxxxxxx1" }}

          assert_redirected_to User.last
          assert_equal(true, User.last.is_member?)
          assert_equal(false, User.last.requires_verification)
        end

        should "not mark users signing up from localhost as restricted" do
          self.remote_addr = "127.0.0.1"

          create(:user, last_logged_in_at: 1.hour.ago, last_ip_addr: "127.0.0.1")
          post users_path, params: { user: { name: "xxx", password: "xxxxxxx1", password_confirmation: "xxxxxxx1" }}

          assert_redirected_to User.last
          assert_equal(true, User.last.is_member?)
          assert_equal(false, User.last.is_restricted?)
          assert_equal(false, User.last.requires_verification)
          assert_equal(true, User.last.user_events.user_creation.exists?(login_session_id: User.last.login_sessions.last.login_id))
        end
      end

      should "return an error for a name, password, or email address of the wrong type" do
        assert_no_difference("User.count") do
          post users_path, params: { user: { name: { a: "x" }, password: "zxcvasdf12", password_confirmation: "zxcvasdf12" }}, as: :json
          assert_response 422
          assert_not_empty(response.parsed_body.dig("errors", "name"))

          post users_path, params: { user: { name: "new_user", password: ["zxcvasdf12"], password_confirmation: ["zxcvasdf12"] }}, as: :json
          assert_response 422
          assert_not_empty(response.parsed_body.dig("errors", "password"))

          post users_path, params: { user: { name: "new_user", password: "zxcvasdf12", password_confirmation: "zxcvasdf12", email_address: { address: ["a@gmail.com"] }}}, as: :json
          assert_response 422
          assert_not_empty(response.parsed_body.dig("errors", "email_address.address"))
        end
      end

      should "create an account without an email address when it's null" do
        post users_path(format: :json), params: { user: { name: "aaa", password: "xxxxxxx1", password_confirmation: "xxxxxxx1", email_address: nil }}, as: :json

        assert_response 201
        assert_nil(User.find_by_name("aaa").email_address)
      end

      should "create an account without an email address when it's blank" do
        post users_path(format: :json), params: { user: { name: "bbb", password: "xxxxxxx1", password_confirmation: "xxxxxxx1", email_address: "" }}, as: :json

        assert_response 201
        assert_nil(User.find_by_name("bbb").email_address)
      end
    end

    context "edit action" do
      should "redirect to the user's settings" do
        get "/users/#{@user.id}/edit?tab=advanced"
        assert_redirected_to user_settings_path(@user, tab: "advanced")
      end
    end

    context "update action" do
      should "update a user" do
        put_auth user_path(@user), @user, params: { user: { favorite_tags: "xyz" }}

        assert_redirected_to settings_path
        assert_equal("xyz", @user.reload.favorite_tags)
      end

      should "return an error for an unknown theme" do
        put_auth user_path(@user), @user, params: { user: { theme: "bogus" }}, as: :json

        assert_response 422
        assert_equal("auto", @user.reload.theme)
      end

      should "not allow a user to update another user's settings" do
        put_auth user_path(@user), create(:superadmin_user), params: { user: { per_page: 123 }}

        assert_response 403
        assert_equal(20, @user.reload.per_page)
      end

      context "for a Member-level user" do
        should "allow disabling the private favorites option" do
          @user = create(:user, enable_private_favorites: true)
          put_auth user_path(@user), @user, params: { user: { enable_private_favorites: false }}

          assert_redirected_to settings_path
          assert_equal(false, @user.reload.enable_private_favorites)
        end

        should "not allow enabling the private favorites option" do
          @user = create(:user, enable_private_favorites: false)
          put_auth user_path(@user), @user, params: { user: { enable_private_favorites: true }}

          assert_redirected_to settings_path
          assert_equal(false, @user.reload.enable_private_favorites)
        end

        should "keep private favorites on when a user demoted from Gold saves other settings" do
          user = create(:gold_user, enable_private_favorites: true)
          user.update!(level: User::Levels::MEMBER)
          put_auth user_path(user, format: :json), user, params: { user: { enable_private_favorites: true, per_page: 50 }}

          assert_response 204
          assert_equal([true, 50], [user.reload.enable_private_favorites, user.per_page])
        end
      end

      context "for a Gold-level user" do
        should "allow enabling the private favorites option" do
          @user = create(:gold_user, enable_private_favorites: false)
          put_auth user_path(@user), @user, params: { user: { enable_private_favorites: true }}

          assert_redirected_to settings_path
          assert_equal(true, @user.reload.enable_private_favorites)
        end
      end

      context "changing the level" do
        should "not work" do
          @superadmin = create(:superadmin_user)
          put_auth user_path(@user), @superadmin, params: { user: { level: User::Levels::BUILDER }}

          assert_response 403
          assert_equal(User::Levels::MEMBER, @user.reload.level)
        end
      end

      context "for a banned user" do
        should "allow the user to edit their settings" do
          @user = create(:banned_user)
          put_auth user_path(@user), @user, params: { user: { favorite_tags: "xyz" }}

          assert_equal("xyz", @user.reload.favorite_tags)
        end
      end

      should "accept a number for the theme in JSON" do
        user = create(:user, theme: "auto")
        put_auth user_path(user, format: :json), user, params: { user: { theme: 50 }}, as: :json

        assert_response 204
        assert_equal("light", user.reload.theme)
      end

      should "not break any pages when text settings are set to null" do
        user = create(:user, favorite_tags: "a", blacklisted_tags: "b", custom_style: "span { color: red; }")
        post = create(:post)
        put_auth user_path(user, format: :json), user, params: { user: { favorite_tags: nil, blacklisted_tags: nil, custom_style: nil }}, as: :json
        assert_response 204
        assert_equal([nil, nil], [user.reload.favorite_tags, user.custom_style])

        get posts_path
        assert_response :success

        get post_path(post)
        assert_response :success

        get user_path(user)
        assert_response :success

        get settings_path
        assert_response :success

        get custom_style_users_path(format: :css)
        assert_response :success
      end

      should "return an error for true or false in settings that take a number or a name" do
        user = create(:user, theme: "dark", comment_threshold: -8, per_page: 40)

        put_auth user_path(user, format: :json), user, params: { user: { theme: false }}, as: :json
        assert_response 422

        put_auth user_path(user, format: :json), user, params: { user: { comment_threshold: true }}, as: :json
        assert_response 422

        put_auth user_path(user, format: :json), user, params: { user: { per_page: false }}, as: :json
        assert_response 422
        assert_equal(["dark", -8, 40], user.reload.values_at(:theme, :comment_threshold, :per_page))
      end
    end

    context "promote action" do
      should "work for a moderator" do
        get_auth promote_user_path(@user), create(:moderator_user), reauthenticate: true

        assert_response :success
        assert_select "option[value='#{User::Levels::BUILDER}']"
        assert_select "option[value='#{User::Levels::MEMBER}']", count: 0
        assert_select "option[value='#{User::Levels::MODERATOR}']", count: 0
      end

      should "not offer the superadmin level to the owner" do
        get_auth promote_user_path(@user), create(:superadmin_user), reauthenticate: true

        assert_response :success
        assert_select "option[value=#{User::Levels::ADMIN}]", count: 1
        assert_select "option[value=#{User::Levels::SUPERADMIN}]", count: 0
      end

      should "not work for a regular user" do
        get_auth promote_user_path(@user), @user, reauthenticate: true

        assert_response 403
      end

      should "redirect to the confirm password page if the moderator hasn't recently reauthenticated" do
        get_auth promote_user_path(@user), create(:moderator_user)

        assert_redirected_to confirm_password_session_path(url: promote_user_path(@user))
      end
    end

    context "demote action" do
      should "work for a moderator" do
        get_auth demote_user_path(@user), create(:moderator_user), reauthenticate: true

        assert_response :success
        assert_select "option[value='#{User::Levels::RESTRICTED}']"
        assert_select "option[value='#{User::Levels::MEMBER}']", count: 0
      end

      should "not work for a regular user" do
        get_auth demote_user_path(@user), @user, reauthenticate: true

        assert_response 403
      end

      should "redirect to the confirm password page if the moderator hasn't recently reauthenticated" do
        get_auth demote_user_path(@user), create(:moderator_user)

        assert_redirected_to confirm_password_session_path(url: demote_user_path(@user))
      end
    end
  end
end
