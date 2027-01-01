require "test_helper"

class BansControllerTest < ActionDispatch::IntegrationTest
  context "A bans controller" do
    context "new action" do
      should "render for a mod" do
        get_auth new_ban_path, create(:moderator_user), reauthenticate: true

        assert_response :success
        assert_select "input[name='ban[user_name]']"
        assert_select "input[name='ban[user_id]']", count: 0
        assert_select "input[type=checkbox]", count: 0
        assert_select "select[name='ban[duration]']"
        assert_select "input[type=submit][value='Ban']"
      end

      should "enable the ban button for a user whose ban just expired" do
        user = create(:ban, duration: 1.day).user

        travel_to(2.days.from_now) do
          get_auth new_ban_path(ban: { user_id: user.id }), create(:moderator_user), reauthenticate: true

          assert_response :success
          assert_select "input[type=submit][value=Ban]:not([disabled])"
        end
      end

      should "redirect to the confirm password page if the moderator hasn't recently reauthenticated" do
        get_auth new_ban_path, create(:moderator_user)

        assert_redirected_to confirm_password_session_path(url: new_ban_path)
      end

      should "not render for a regular user" do
        get_auth new_ban_path, create(:user), reauthenticate: true

        assert_response 403
      end

      should "not allow banning a user who is already banned" do
        ban = create(:ban)
        get_auth new_ban_path(ban: { user_id: ban.user_id }), create(:moderator_user), reauthenticate: true

        assert_response :success
        assert_select "input[type=submit][value='Ban'][disabled]"
      end

      should "ask for the user's name when the user doesn't exist" do
        get_auth new_ban_path(ban: { user_id: 0 }), create(:moderator_user), reauthenticate: true

        assert_response :success
        assert_select "input[name='ban[user_name]']"
      end

      context "for a user with recent content" do
        setup do
          @user = create(:user)
        end

        should "offer to delete their pending posts, comments, and forum posts" do
          create_list(:pending_post, 2, uploader: @user)
          create(:post, uploader: @user)
          create(:comment, creator: @user)
          topic = create(:forum_topic, creator: @user)
          create(:forum_post, topic: topic, creator: @user)
          get_auth new_ban_path(ban: { user_id: @user.id }), create(:moderator_user), reauthenticate: true

          assert_response :success
          assert_select "input[type=hidden][name='ban[user_id]'][value='#{@user.id}']"
          assert_select "input[type=submit][value='Ban']:not([disabled])"
          assert_select "label[for=ban_delete_posts]", text: "Delete 2 pending posts"
          assert_select "input[name='ban[post_deletion_reason]']"
          assert_select "label[for=ban_delete_comments]", text: "Delete 1 comments"
          assert_select "label[for=ban_delete_forum_posts]", text: "Delete #{@user.forum_posts.count} forum posts and 1 forum topics"
        end

        should "not mention forum topics if they haven't created any" do
          create(:forum_post, creator: @user, topic: create(:forum_topic))
          get_auth new_ban_path(ban: { user_id: @user.id }), create(:moderator_user), reauthenticate: true

          assert_response :success
          assert_select "label[for=ban_delete_forum_posts]", text: "Delete 1 forum posts"
        end

        should "only offer to delete their votes to admins" do
          create(:post_vote, user: @user)
          create(:comment_vote, user: @user)

          get_auth new_ban_path(ban: { user_id: @user.id }), create(:admin_user), reauthenticate: true
          assert_response :success
          assert_select "label[for=ban_delete_post_votes]", text: "Delete 1 post votes"
          assert_select "label[for=ban_delete_comment_votes]", text: "Delete 1 comment votes"

          get_auth new_ban_path(ban: { user_id: @user.id }), create(:moderator_user), reauthenticate: true
          assert_response :success
          assert_select "input[type=checkbox]", count: 0
        end

        should "not offer to delete content that is old or already deleted" do
          create(:pending_post, uploader: @user, created_at: 4.days.ago)
          create(:comment, creator: @user, created_at: 4.days.ago)
          create(:comment, creator: @user, is_deleted: true)
          create(:forum_post, creator: @user, topic: create(:forum_topic), created_at: 4.days.ago)
          get_auth new_ban_path(ban: { user_id: @user.id }), create(:moderator_user), reauthenticate: true

          assert_response :success
          assert_select "input[type=checkbox]", count: 0
        end

        context "when the moderator is in another time zone" do
          # Requests set Time.zone to the user's time zone.
          teardown { Time.zone = nil } # rubocop:disable Rails/TimeZoneAssignment

          should "link to the same pending posts and comments that the ban form counts" do
            travel_to(Time.utc(2026, 12, 31, 21, 0)) do
              mod = create(:moderator_user, time_zone: "Tokyo")
              spammer = create(:user)
              create(:pending_post, uploader: spammer, created_at: 73.hours.ago)
              new_post = create(:pending_post, uploader: spammer, created_at: 71.hours.ago)
              create(:comment, creator: spammer, created_at: 73.hours.ago)
              new_comment = create(:comment, creator: spammer, created_at: 71.hours.ago)

              get_auth new_ban_path(ban: { user_id: spammer.id }), mod, reauthenticate: true
              assert_response :success
              assert_select "label[for=ban_delete_posts]", text: "Delete 1 pending posts"
              assert_select "label[for=ban_delete_comments]", text: "Delete 1 comments"
              posts_link = css_select("form a[href^='/posts?']").first["href"]
              comments_link = css_select("form a[href^='/comments?']").first["href"]

              get_auth posts_link, mod, as: :json
              assert_equal([new_post.id], response.parsed_body.pluck("id"))

              get_auth "#{comments_link}&group_by=comment", mod, as: :json
              assert_equal([new_comment.id], response.parsed_body.pluck("id"))
            end
          end
        end
      end

      should "link the user's other accounts to user events that include the accounts shown" do
        user = create(:user)
        event = create(:user_event, user: user, ip_addr: "1.2.3.4")
        create(:user_event, user: user, ip_addr: "2600:1700:1:2::1")
        session_user = create(:user, name: "same_session")
        ipv4_user = create(:user, name: "same_ipv4")
        ipv6_user = create(:user, name: "same_ipv6")
        create(:user_event, user: session_user, session_id: event.session_id, ip_addr: "5.6.7.8")
        create(:user_event, user: ipv4_user, ip_addr: "1.2.3.99")
        create(:user_event, user: ipv6_user, ip_addr: "2600:1700:1:2::9")
        create(:ip_geolocation, ip_addr: "1.2.3.4")
        create(:ip_geolocation, ip_addr: "1.2.3.99", city: "Paris", country: "FR")
        create(:ip_geolocation, ip_addr: "2600:1700:1:2::1")
        create(:ip_geolocation, ip_addr: "2600:1700:1:2::9", city: "Lyon", country: "FR")

        get_auth new_ban_path(ban: { user_id: user.id }), create(:moderator_user), reauthenticate: true
        assert_response :success
        links = css_select("a.inactive-link[href^='/user_events']").to_h { |link| [link.text, link["href"]] }
        assert_equal([event.session_id[0..6], "1.2.3.0/24", "Paris, FR", "2600:1700:1:2::/64", "Lyon, FR"].sort, links.keys.sort)

        get links[event.session_id[0..6]]
        assert_response :success
        assert_select "#c-user-events a", text: "same session"
        assert_select "#c-user-events a", text: "same ipv4", count: 0

        get links["1.2.3.0/24"]
        assert_response :success
        assert_select "#c-user-events a", text: "same ipv4"
        assert_select "#c-user-events a", text: "same ipv6", count: 0

        get links["Paris, FR"]
        assert_response :success
        assert_select "#c-user-events a", text: "same ipv4"
        assert_select "#c-user-events a", text: "same ipv6", count: 0

        get links["2600:1700:1:2::/64"]
        assert_response :success
        assert_select "#c-user-events a", text: "same ipv6"
        assert_select "#c-user-events a", text: "same ipv4", count: 0
      end
    end

    context "edit action" do
      should "render for a mod" do
        ban = create(:ban)
        get_auth edit_ban_path(ban), create(:moderator_user), reauthenticate: true

        assert_response :success
        assert_select "input[name='ban[reason]'][value='#{ban.reason}']"
      end

      should "redirect to the confirm password page if the moderator hasn't recently reauthenticated" do
        @ban = create(:ban)
        get_auth edit_ban_path(@ban), create(:moderator_user)

        assert_redirected_to confirm_password_session_path(url: edit_ban_path(@ban))
      end

      should "not render for a regular user" do
        get_auth edit_ban_path(create(:ban)), create(:user), reauthenticate: true

        assert_response 403
      end

      should "only let active bans be changed or removed" do
        get_auth edit_ban_path(create(:ban)), create(:moderator_user), reauthenticate: true
        assert_response :success
        assert_select "input[type=submit][value='Unban']:not([disabled])"
        assert_select "input[type=submit][value='Update']:not([disabled])"

        get_auth edit_ban_path(create(:ban, created_at: 1.month.ago, duration: 1.day)), create(:moderator_user), reauthenticate: true
        assert_response :success
        assert_select "input[type=submit][value='Unban'][disabled]"
        assert_select "input[type=submit][value='Update'][disabled]"
      end

      should "select the ban's duration" do
        ban = create(:ban, duration: 3.months)

        get_auth edit_ban_path(ban), create(:moderator_user), reauthenticate: true

        assert_response :success
        assert_select "select[name='ban[duration]'] option[selected]", count: 1, text: "3 months"
      end
    end

    context "show action" do
      should "render" do
        @ban = create(:ban)
        get ban_path(@ban)

        assert_redirected_to bans_path(search: { id: @ban.id })
      end
    end

    context "index action" do
      setup do
        @mod = create(:mod_user)
        @ban1 = create(:ban, created_at: 1.week.ago, duration: 1.day)
        @ban2 = create(:ban, user: build(:builder_user), reason: "blah", banner: @mod, duration: 100.years)
      end

      should "return 422 for true/false params that aren't true or false" do
        get bans_path, params: { search: { expired: "abc" }}, as: :json
        assert_response 422
        assert_equal("expired must be true or false", response.parsed_body["message"])
      end

      should "list the bans" do
        get bans_path

        assert_response :success
        assert_select "[data-id='#{@ban1.id}']"
        assert_select ".prose", text: /blah/
      end

      should "not return more than 200 bans per page in HTML, or 1000 in the API" do
        Ban.insert_all!(Array.new(200) { @ban1.attributes.slice(*Ban.column_names).except("id") }) # rubocop:disable Rails/SkipsModelValidations

        get bans_path(limit: 1000), as: :json
        assert_response :success
        assert_operator(response.parsed_body.size, :>, 200)

        get bans_path(limit: 1000)
        assert_response :success
        assert_select "tbody tr", count: 200
      end

      should respond_to_search.with { [@ban2, @ban1] }
      should respond_to_search(reason_matches: "blah").with { @ban2 }
      should respond_to_search(expired: "true").with { @ban1 }

      should "order bans by when they expire" do
        newest_ban = create(:ban, duration: 3.days)

        get bans_path(search: { order: "expires_at_desc" }), as: :json
        assert_equal([@ban2.id, newest_ban.id, @ban1.id], response.parsed_body.pluck("id"))
      end

      should respond_to_search(expired: "false").with { @ban2 }
      should respond_to_search(duration: "<1w").with { @ban1 }
      should respond_to_search(duration_lt: "1w").with { @ban1 }
      should respond_to_search(duration_gt: "999999999999y").with { [] }
      should respond_to_search(duration: "<999999999999y").with { [@ban2, @ban1] }

      should "return 422 for an invalid duration" do
        get bans_path(format: :json, search: { duration_eq: "x" })
        assert_response 422
        assert_match(/duration_eq must be a duration/, response.parsed_body["message"])
      end

      should "find bans by a duration in days or weeks" do
        week = create(:ban, duration: 1.week)
        create(:ban, duration: 1.day)

        get bans_path(format: :json, search: { duration: "1w" })
        assert_response :success
        assert_equal([week.id], response.parsed_body.pluck("id"))
      end

      should respond_to_search(banner_name: -> { @mod.name }).with { @ban2 }
      should respond_to_search(banner: { level: User::Levels::MODERATOR }).with { @ban2 }
    end

    context "create action" do
      should "return an error for a user ID that isn't a whole number" do
        user = create(:user)
        post_auth bans_path, create(:mod_user), reauthenticate: true, params: { ban: { duration: 1.day.iso8601, reason: "xxx", user_id: "#{user.id}abc" }}, as: :json

        assert_response 422
        assert_equal(["must exist"], response.parsed_body.dig("errors", "user"))
        assert_equal(false, user.reload.is_banned?)
      end

      should "allow mods to ban members" do
        assert_difference("Ban.count", 1) do
          @user = create(:user)
          @mod = create(:mod_user)
          post_auth bans_path, @mod, reauthenticate: true, params: { ban: { duration: 1.day.iso8601, reason: "xxx", user_id: @user.id }}

          assert_redirected_to @user
          assert_equal(true, @user.reload.is_banned?)
          assert_equal(1.day, @user.active_ban.duration)
          assert_match(/banned <@#{@user.name}> 1 day: xxx/, ModAction.last.description)
          assert_equal(@user, ModAction.last.subject)
          assert_equal(@mod, ModAction.last.creator)
        end
      end

      should "demote mods to member when an admin bans them" do
        @admin = create(:admin_user)
        @mod = create(:mod_user)
        post_auth bans_path, @admin, reauthenticate: true, params: { ban: { duration: 1.day.iso8601, reason: "xxx", user_id: @mod.id }}

        assert_redirected_to @mod
        assert_equal(true, @mod.reload.is_banned?)
        assert_equal(User::Levels::MEMBER, @mod.level)
      end

      should "not ban the user if the moderator hasn't recently reauthenticated" do
        @user = create(:user)
        post_auth bans_path, create(:mod_user), params: { ban: { duration: 1.day.iso8601, reason: "xxx", user_id: @user.id }}

        assert_redirected_to confirm_password_session_path(url: bans_path)
        assert_equal(false, @user.reload.is_banned?)
      end

      should "not allow mods to ban admins" do
        assert_difference("Ban.count", 0) do
          @admin = create(:admin_user)
          @mod = create(:mod_user)
          post_auth bans_path, @mod, reauthenticate: true, params: { ban: { duration: 1.day.iso8601, reason: "xxx", user_id: @admin.id }}

          assert_response 403
          assert_equal(false, @admin.reload.is_banned?)
        end
      end

      should "not allow mods to ban other mods" do
        assert_difference("Ban.count", 0) do
          @mod = create(:mod_user)
          @mod2 = create(:mod_user)
          post_auth bans_path, @mod, reauthenticate: true, params: { ban: { duration: 1.day.iso8601, reason: "xxx", user_id: @mod2.id }}

          assert_response 403
          assert_equal(false, @mod2.reload.is_banned?)
        end
      end

      should "not allow regular users to ban anyone" do
        assert_difference("Ban.count", 0) do
          @user = create(:user)
          @mod = create(:mod_user)
          post_auth bans_path, @user, reauthenticate: true, params: { ban: { duration: 1.day.iso8601, reason: "xxx", user_id: @mod.id }}

          assert_response 403
          assert_equal(false, @mod.reload.is_banned?)
        end
      end

      should "delete the user's pending posts when the moderator is in safe mode" do
        @user = create(:user)
        @post = create(:pending_post, uploader: @user, rating: "e")
        @mod = create(:mod_user, enable_safe_mode: true)
        post_auth bans_path, @mod, reauthenticate: true, params: { ban: { duration: 1.day.iso8601, reason: "xxx", user_id: @user.id, delete_posts: true, post_deletion_reason: "off-topic" }}

        assert_redirected_to @user
        assert_equal(true, @post.reload.is_deleted?)
      end

      should "not ban the user if the post deletion reason is too long" do
        @user = create(:user)
        @post = create(:pending_post, uploader: @user)
        post_auth bans_path, create(:mod_user), reauthenticate: true, params: { ban: { duration: 1.day.iso8601, reason: "xxx", user_id: @user.id, delete_posts: true, post_deletion_reason: "x" * 141 }}

        assert_response :success
        assert_match(/Post deletion reason is too long/, response.body)
        assert_equal(false, @user.reload.is_banned?)
        assert_equal(false, @post.reload.is_deleted?)
      end

      should "not allow users to be double banned" do
        @ban = create(:ban, duration: 1.week)
        @mod = create(:mod_user)

        assert_difference("Ban.count", 0) do
          post_auth bans_path, @mod, reauthenticate: true, params: { ban: { duration: 1.day.iso8601, reason: "xxx", user_id: @ban.user.id }}
          assert_response :success
        end
      end

      should "allow banning a user whose ban just expired" do
        user = create(:ban, duration: 1.day).user

        travel_to(2.days.from_now) do
          assert_difference("Ban.count", 1) do
            post_auth bans_path, create(:mod_user), reauthenticate: true, params: { ban: { duration: 3.days.iso8601, reason: "xxx", user_id: user.id }}
          end

          assert_redirected_to user
          assert_equal(true, user.reload.is_banned?)
          assert_equal(3.days, user.active_ban.duration)
        end
      end

      should "not raise an exception on a blank username" do
        @mod = create(:mod_user)
        post_auth bans_path, @mod, reauthenticate: true, params: {}
        assert_response :success
      end

      should "show the form again with an error when the user ID doesn't exist" do
        mod = create(:moderator_user)

        assert_no_difference("Ban.count") do
          post_auth bans_path, mod, params: { ban: { user_id: 0, reason: "spam", duration: 1.day.iso8601 }}, reauthenticate: true
          assert_select "input[name='ban[reason]'][value=spam]"
          assert_select "#page", text: /User must exist/

          post_auth bans_path(format: :json), mod, params: { ban: { user_id: 0, reason: "spam", duration: 1.day.iso8601 }}, reauthenticate: true
          assert_response 422
          assert_equal(["must exist"], response.parsed_body.dig("errors", "user"))
        end
      end

      should "show the form again with an error when the user name doesn't exist" do
        post_auth bans_path, create(:moderator_user), params: { ban: { user_name: "nobody", reason: "spam", duration: "P1D" }}, reauthenticate: true

        assert_match(/User must exist/, response.body)
        assert_select "input[name='ban[reason]'][value='spam']"
        assert_equal(0, Ban.count)
      end

      should "show the form again for a duration that's too long for the database" do
        user = create(:user)
        mod = create(:moderator_user)

        post_auth bans_path, mod, params: { ban: { user_id: user.id, reason: "spam", duration: "P99999999999Y" }}, reauthenticate: true
        assert_response :success
        assert_select "input[name='ban[reason]'][value='spam']"
        assert_match(/is not a valid ban duration/, response.body)

        post_auth bans_path(format: :json), mod, params: { ban: { user_id: user.id, reason: "spam", duration: "P99999999999Y" }}, reauthenticate: true
        assert_response 422
        assert_match(/is not a valid ban duration/, response.body)

        post_auth bans_path(format: :json), mod, params: { ban: { user_id: user.id, reason: "spam", duration: "PT999999999999999999999999999999S" }}, reauthenticate: true
        assert_response 422
        assert_equal(false, user.reload.is_banned?)
      end

      should "keep the scores and favorite count right when the user's votes are deleted" do
        user = travel_to(1.month.ago) { create(:user) }
        spammer = travel_to(1.month.ago) { create(:user) }
        mod = travel_to(1.month.ago) { create(:moderator_user) }
        admin = travel_to(1.month.ago) { create(:admin_user) }

        post = create(:post)
        comment = create(:comment, post: post, creator: user)
        create(:post_vote, post: post, user: user, score: 1)
        create(:favorite, post: post, user: spammer)
        create(:comment_vote, comment: comment, user: spammer, score: -1)
        assert_equal([2, 2, 0, 1], post.reload.slice(:score, :up_score, :down_score, :fav_count).values)
        assert_equal(-1, comment.reload.score)

        post_auth bans_path, admin, params: { ban: { user_id: spammer.id, duration: 3.days.iso8601, reason: "spam", delete_post_votes: true, delete_comment_votes: true }}, reauthenticate: true

        assert_redirected_to spammer
        assert_equal([1, 1, 0, 1], post.reload.slice(:score, :up_score, :down_score, :fav_count).values)
        assert_equal(0, comment.reload.score)
        assert_equal(1, spammer.reload.favorite_count)
      end
    end

    context "update action" do
      should "show an error for an invalid duration" do
        ban = create(:ban)
        put_auth ban_path(ban), create(:moderator_user), reauthenticate: true, params: { ban: { duration: "foo" }}

        assert_response :success
        assert_match(/not a valid ban duration/, response.body)
        assert_equal(ban.duration, ban.reload.duration)
      end

      should "show the edit form again for a duration that isn't one of the options" do
        ban = create(:ban, duration: 3.days)
        put_auth ban_path(ban), create(:moderator_user), params: { ban: { duration: "P4D" }}, reauthenticate: true

        assert_select "select[name='ban[duration]']"
        assert_equal(3.days, ban.reload.duration)
      end

      should "not change a ban to a duration that's too long for the database" do
        ban = create(:ban, duration: 1.day)

        put_auth ban_path(ban), create(:moderator_user), params: { ban: { duration: "P99999999999Y" }}, reauthenticate: true
        assert_response :success
        assert_match(/is not a valid ban duration/, response.body)
        assert_equal(1.day, ban.reload.duration)
      end

      should "allow mods to change the ban reason" do
        @ban = create(:ban, reason: "old reason")
        @mod = create(:moderator_user)
        put_auth ban_path(@ban.id), @mod, reauthenticate: true, params: { ban: { reason: "xxx" }}

        assert_redirected_to @ban.user
        assert_equal("xxx", @ban.reload.reason)
        assert_equal(true, @ban.user.is_banned?)

        assert_equal("updated ban reason from \"old reason\" to \"xxx\" for <@#{@ban.user.name}>", ModAction.last.description)
        assert_equal("user_ban_update", ModAction.last.category)
        assert_equal(@ban.user, ModAction.last.subject)
        assert_equal(@mod, ModAction.last.creator)
      end

      should "keep the duration when only the reason is changed" do
        ban = create(:ban, duration: 3.days)
        put_auth ban_path(ban, format: :json), create(:moderator_user), params: { ban: { reason: "new" }}, as: :json, reauthenticate: true

        assert_response 204
        assert_equal("new", ban.reload.reason)
        assert_equal(3.days, ban.duration)
      end

      should "unban the user if the ban duration is reduced" do
        @user = create(:user)
        @mod = create(:moderator_user)
        @ban = create(:ban, user: @user, created_at: 6.months.ago, duration: 1.year)
        assert_equal(true, @user.reload.is_banned?)

        put_auth ban_path(@ban.id), @mod, reauthenticate: true, params: { ban: { duration: 1.day.iso8601 }}

        assert_redirected_to @user
        assert_equal(1.day, @ban.reload.duration)
        assert_equal(false, @user.reload.is_banned?)

        assert_equal("updated ban duration from 1 year to 1 day for <@#{@ban.user.name}>", ModAction.last.description)
        assert_equal("user_ban_update", ModAction.last.category)
        assert_equal(@ban.user, ModAction.last.subject)
        assert_equal(@mod, ModAction.last.creator)
      end

      should "allow a ban to be updated in its last hour when daylight saving time started during the ban" do
        travel_to(Time.utc(2020, 3, 12, 11, 30))
        @ban = create(:ban, created_at: Time.utc(2020, 3, 5, 12), duration: 7.days, reason: "old reason")
        @mod = create(:moderator_user, time_zone: "Eastern Time (US & Canada)")
        put_auth ban_path(@ban), @mod, reauthenticate: true, params: { ban: { reason: "xxx" }}

        assert_redirected_to @ban.user
        assert_equal("xxx", @ban.reload.reason)
      end

      should "not allow expired bans to be updated" do
        @user = create(:user)
        @mod = create(:moderator_user)
        @ban = create(:ban, user: @user, created_at: 6.months.ago, duration: 1.day)
        assert_equal(false, @user.reload.is_banned?)

        put_auth ban_path(@ban.id), @mod, reauthenticate: true, params: { ban: { reason: "xxx", duration: 1.year.iso8601 }}

        assert_response :success
        assert_equal(1.day, @ban.reload.duration)
        assert_equal(false, @user.reload.is_banned?)
        assert_equal(false, ModAction.user_ban_update.exists?)
      end

      should "not update the ban if the moderator hasn't recently reauthenticated" do
        @ban = create(:ban, reason: "old reason")
        put_auth ban_path(@ban), create(:mod_user), params: { ban: { reason: "xxx" }}

        assert_redirected_to confirm_password_session_path(url: ban_path(@ban))
        assert_equal("old reason", @ban.reload.reason)
      end

      should "not allow regular users to update a ban" do
        @ban = create(:ban)
        put_auth ban_path(@ban.id), create(:user), reauthenticate: true, params: { ban: { reason: "xxx", duration: 1.day.iso8601 }}

        assert_response 403
        assert_not_equal("xxx", @ban.reload.reason)
      end
    end

    context "destroy action" do
      should "allow mods to destroy a ban" do
        @ban = create(:ban)
        @mod = create(:mod_user)

        assert_difference("Ban.count", -1) do
          delete_auth ban_path(@ban.id), @mod, reauthenticate: true

          assert_redirected_to @ban.user
          assert_equal("Ban removed", flash[:notice])
          assert_equal(false, @ban.user.reload.is_banned?)
          assert_match(/unbanned <@#{@ban.user.name}>/, ModAction.last.description)
          assert_equal(@ban.user, ModAction.last.subject)
          assert_equal(@mod, ModAction.last.creator)
        end
      end

      should "not allow mods to destroy an expired ban" do
        @ban = create(:ban, created_at: 6.months.ago, duration: 1.day)
        @mod = create(:mod_user)

        assert_no_difference("Ban.count") do
          delete_auth ban_path(@ban.id), @mod, reauthenticate: true
        end

        assert_redirected_to @ban.user
        assert_not_equal("Ban removed", flash[:notice])
      end

      should "say why an expired ban can't be removed" do
        ban = create(:ban, created_at: 6.months.ago, duration: 1.day)
        delete_auth ban_path(ban), create(:mod_user), reauthenticate: true

        assert_redirected_to ban.user
        assert_match(/You can't update an expired ban/, flash[:notice])
        assert_equal(true, Ban.exists?(ban.id))
      end

      should "not destroy the ban if the moderator hasn't recently reauthenticated" do
        @ban = create(:ban)
        delete_auth ban_path(@ban), create(:mod_user)

        assert_redirected_to confirm_password_session_path(url: ban_path(@ban))
        assert_equal(true, @ban.reload.persisted?)
      end

      should "not allow regular users to destroy a ban" do
        @ban = create(:ban)
        delete_auth ban_path(@ban.id), create(:user), reauthenticate: true

        assert_response 403
        assert_equal(true, @ban.user.reload.is_banned?)
        assert_equal(true, @ban.reload.persisted?)
      end
    end
  end
end
