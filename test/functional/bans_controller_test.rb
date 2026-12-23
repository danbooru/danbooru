require "test_helper"

class BansControllerTest < ActionDispatch::IntegrationTest
  context "A bans controller" do
    context "new action" do
      should "render for a mod" do
        get_auth new_ban_path, create(:moderator_user), reauthenticate: true

        assert_response :success
      end

      should "redirect to the confirm password page if the moderator hasn't recently reauthenticated" do
        get_auth new_ban_path, create(:moderator_user)

        assert_redirected_to confirm_password_session_path(url: new_ban_path)
      end

      should "not render for a regular user" do
        get_auth new_ban_path, create(:user), reauthenticate: true

        assert_response 403
      end
    end

    context "edit action" do
      should "render for a mod" do
        get_auth edit_ban_path(create(:ban)), create(:moderator_user), reauthenticate: true

        assert_response :success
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

      should "render" do
        get bans_path
        assert_response :success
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

      should "return 422 for an invalid duration" do
        get bans_path(format: :json, search: { duration_eq: "x" })
        assert_response 422
        assert_match(/duration_eq must be a duration/, response.parsed_body["message"])
      end

      should respond_to_search(banner_name: -> { @mod.name }).with { @ban2 }
      should respond_to_search(banner: { level: User::Levels::MODERATOR }).with { @ban2 }
    end

    context "create action" do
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

      should "not allow users to be double banned" do
        @ban = create(:ban, duration: 1.week)
        @mod = create(:mod_user)

        assert_difference("Ban.count", 0) do
          post_auth bans_path, @mod, reauthenticate: true, params: { ban: { duration: 1.day.iso8601, reason: "xxx", user_id: @ban.user.id }}
          assert_response :success
        end
      end

      should "not raise an exception on a blank username" do
        @mod = create(:mod_user)
        post_auth bans_path, @mod, reauthenticate: true, params: {}
        assert_response :success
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
