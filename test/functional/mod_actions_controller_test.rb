require "test_helper"

class ModActionsControllerTest < ActionDispatch::IntegrationTest
  context "The mod actions controller" do
    should "return 404 for actions that don't exist" do
      @mod_action = create(:mod_action)
      @admin = create(:admin_user)

      post_auth "/mod_actions", @admin
      assert_response 404

      get_auth "/mod_actions/new", @admin
      assert_response 404

      get_auth "/mod_actions/#{@mod_action.id}/edit", @admin
      assert_response 404

      put_auth "/mod_actions/#{@mod_action.id}", @admin
      assert_response 404

      delete_auth "/mod_actions/#{@mod_action.id}", @admin
      assert_response 404
    end

    context "index action" do
      should "list the mod actions" do
        mod_action = create(:mod_action)
        get mod_actions_path

        assert_response :success
        assert_select "#mod-action-#{mod_action.id} .created-column a[href='#{user_path(mod_action.creator)}']", text: mod_action.creator.pretty_name
      end

      should "link to the subject of the mod action" do
        mod_action = create(:mod_action)
        get mod_actions_path

        assert_response :success
        assert_select "#mod-action-#{mod_action.id} a[href='#{post_path(mod_action.subject)}']", text: "Details", count: 1
      end

      should "link admins to the details of a news update" do
        news_update = create(:news_update)

        get_auth mod_actions_path, create(:admin_user)
        assert_response :success
        assert_select "a[href='#{news_update_path(news_update)}']", text: "Details", count: 1

        get_auth news_update_path(news_update), create(:admin_user)
        assert_redirected_to news_updates_path(search: { id: news_update.id })
      end

      should "list the permanent deletion of a post" do
        admin = create(:admin_user)
        post = create(:post_with_file)
        post.expunge!(admin)
        get mod_actions_path

        assert_response :success
        assert_select "tr[id^='mod-action-']", text: /permanently deleted post ##{post.id}/
        assert_select "a", text: "Details", count: 0
      end

      should "only link to the user actions page for moderators" do
        get_auth mod_actions_path, create(:moderator_user)
        assert_select "a#subnav-user-actions[href='#{user_actions_path}']", count: 1

        get_auth mod_actions_path, create(:user)
        assert_response :success
        assert_select "#subnav-user-actions", count: 0
      end

      should "work for `Accept: */*`" do
        create(:mod_action, description: "[[test]]")
        get mod_actions_path, headers: { "Accept" => "*/*" }

        assert_response :success
      end

      should "hide ip ban actions from non-moderators" do
        ip_ban = create(:ip_ban)
        create(:mod_action, description: "undeleted ip ban for #{ip_ban.ip_addr}", subject: ip_ban)

        get mod_actions_path(search: { category: "ip_ban_undelete" }), as: :json

        assert_response :success
        assert_equal(0, response.parsed_body.count)
      end

      # Delete it when the XML API is removed.
      should "only list IP ban actions for moderators in XML" do
        mod_action = create(:mod_action, category: "ip_ban_create", subject: create(:ip_ban))

        get_auth mod_actions_path(format: :xml), create(:user)
        assert_response :success
        assert_equal([], response.parsed_body.xpath("mod-actions/mod-action/id").map(&:text))

        get_auth mod_actions_path(format: :xml), create(:moderator_user)
        assert_response :success
        assert_includes(response.parsed_body.xpath("mod-actions/mod-action/id").map(&:text), mod_action.id.to_s)
      end

      should "hide moderation report actions from non-moderators" do
        report = as(create(:user)) { create(:moderation_report, model: create(:comment)) }
        create(:mod_action, description: "handled modreport ##{report.id}", category: "moderation_report_handled", subject: report)

        get mod_actions_path, as: :json

        assert_response :success
        assert_equal(0, response.parsed_body.count)
      end

      should "only show DMCA request actions to superadmins" do
        mod_action = create(:mod_action, category: "dmca_request_handled")

        get_auth mod_actions_path, create(:admin_user), as: :json
        assert_response :success
        assert_equal([], response.parsed_body)

        get_auth mod_action_path(mod_action), create(:admin_user), as: :json
        assert_response 403

        get_auth mod_actions_path, create(:superadmin_user), as: :json
        assert_response :success
        assert_equal([mod_action.id], response.parsed_body.pluck("id"))

        get_auth mod_action_path(mod_action), create(:superadmin_user), as: :json
        assert_response :success
      end

      should "hide email address update actions from non-moderators" do
        create(:mod_action, category: "email_address_update")

        get mod_actions_path, as: :json

        assert_response :success
        assert_equal(0, response.parsed_body.count)
      end

      should "hide password, backup code, and 2FA actions from non-moderators" do
        create(:mod_action, category: "user_password_change")
        create(:mod_action, category: "user_password_reset")
        create(:mod_action, category: "backup_code_send")
        create(:mod_action, category: "user_2fa_disable")
        create(:mod_action, category: "user_logout")

        get mod_actions_path, as: :json
        assert_response :success
        assert_equal(0, response.parsed_body.count)

        get_auth mod_actions_path, create(:moderator_user), as: :json
        assert_response :success
        assert_equal(5, response.parsed_body.count)
      end

      should "find mod actions by category ID" do
        create(:mod_action, category: :user_ban)
        post_delete = create(:mod_action, category: :post_delete)

        get mod_actions_path(search: { category_id: "42" }), as: :json
        assert_equal([post_delete.id], response.parsed_body.pluck("id"))

        get mod_actions_path(search: { category_id_gt: "4" }), as: :json
        assert_equal([post_delete.id], response.parsed_body.pluck("id"))
      end

      context "searching" do
        setup do
          @mod_action = create(:mod_action, description: "blah")
          @promote_action = create(:mod_action, category: "user_level_change", creator: create(:builder_user))
        end

        should respond_to_search.with { [@promote_action, @mod_action] }
        should respond_to_search(order: "created_at_asc").with { [@mod_action, @promote_action] }
        should respond_to_search(category: ModAction.categories["user_level_change"].to_s).with { @promote_action }
        should respond_to_search(description_matches: "blah").with { @mod_action }

        should respond_to_search(creator_name: -> { @promote_action.creator.name }).with { @promote_action }
        should respond_to_search(creator: { level: User::Levels::BUILDER }).with { @promote_action }
      end

      context "category enum searches" do
        setup do
          @ban = create(:mod_action, category: :post_ban)
          @unban = create(:mod_action, category: :post_unban)
        end

        should respond_to_search(category: "post_ban").with { [@ban] }
        should respond_to_search(category: "post_unban").with { [@unban] }
        should respond_to_search(category: "Post_ban").with { [@ban] }
        should respond_to_search(category: "post_ban post_unban").with { [@unban, @ban] }
        should respond_to_search(category: "post_ban,post_unban").with { [@unban, @ban] }
        should respond_to_search(category: "44").with { [@ban] }
        should respond_to_search(category_id: "44").with { [@ban] }
        should respond_to_search(category_id: "44,45").with { [@unban, @ban] }
        should respond_to_search(category_id: ">=44").with { [@unban, @ban] }
      end
    end

    context "show action" do
      should "render" do
        @mod_action = create(:mod_action)
        get mod_action_path(@mod_action)
        assert_redirected_to mod_actions_path(search: { id: @mod_action.id })
      end

      should "render 403 for hidden categories for non-moderators" do
        mod_action = create(:mod_action, category: "email_address_update")

        get_auth mod_action_path(mod_action), create(:user)

        assert_response 403
      end

      should "allow moderators to view hidden categories" do
        mod_action = create(:mod_action, category: "email_address_update")

        get_auth mod_action_path(mod_action), create(:moderator_user)

        assert_redirected_to mod_actions_path(search: { id: mod_action.id })
      end

      should "only show IP ban actions to moderators in the API" do
        mod_action = create(:mod_action, category: "ip_ban_create", subject: create(:ip_ban))

        get_auth mod_action_path(mod_action, format: :json), create(:user)
        assert_response 403

        get_auth mod_action_path(mod_action, format: :json), create(:moderator_user)
        assert_response :success
        assert_equal(mod_action.id, response.parsed_body["id"])
      end
    end
  end
end
