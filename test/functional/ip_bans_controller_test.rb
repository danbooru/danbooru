require "test_helper"

class IpBansControllerTest < ActionDispatch::IntegrationTest
  context "The ip bans controller" do
    setup do
      @admin = create(:admin_user)
      @ip_ban = create(:ip_ban)
    end

    context "new action" do
      should "render" do
        get_auth new_ip_ban_path, @admin, reauthenticate: true

        assert_response :success
        assert_select "input[name='ip_ban[ip_addr]']"
      end

      should "render with an unknown category" do
        get_auth new_ip_ban_path, @admin, params: { ip_ban: { category: "bogus" }}, reauthenticate: true
        assert_response :success
      end
    end

    context "create action" do
      should "require moderators to confirm their password" do
        mod = create(:moderator_user)

        get_auth new_ip_ban_path, mod
        assert_redirected_to confirm_password_session_path(url: new_ip_ban_path)

        assert_no_difference("IpBan.count") do
          post_auth ip_bans_path, mod, params: { ip_ban: { ip_addr: "1.2.3.4", reason: "xyz" }}
          assert_redirected_to confirm_password_session_path(url: ip_bans_path)
        end
      end

      should "not work with an API key" do
        mod = create(:moderator_user)
        api_key = create(:api_key, user: mod, permitted_ip_addresses: ["5.6.7.8"])

        assert_no_difference("IpBan.count") do
          post ip_bans_path(format: :json), params: { ip_ban: { ip_addr: "1.2.3.4", reason: "xyz" }}, headers: { REMOTE_ADDR: "5.6.7.8", HTTP_AUTHORIZATION: "Basic #{::Base64.strict_encode64("#{mod.name}:#{api_key.key}")}" }
          assert_redirected_to confirm_password_session_path(url: ip_bans_path(format: :json))
        end
      end

      should "return an error for a missing reason" do
        assert_no_difference("IpBan.count") do
          post_auth ip_bans_path, @admin, params: { ip_ban: { ip_addr: "1.2.3.4" }}, as: :json, reauthenticate: true
        end

        assert_response 422
      end

      should "return an error for an unknown category" do
        assert_no_difference("IpBan.count") do
          post_auth ip_bans_path, @admin, params: { ip_ban: { ip_addr: "1.2.3.4", reason: "xyz", category: "bogus" }}, as: :json, reauthenticate: true
        end

        assert_response 422
      end

      should "return an error for a blank category" do
        assert_no_difference("IpBan.count") do
          post_auth ip_bans_path, @admin, params: { ip_ban: { ip_addr: "1.2.3.4", reason: "xyz", category: nil }}, as: :json, reauthenticate: true
          assert_response 422
          assert_equal(["is not included in the list"], response.parsed_body.dig("errors", "category"))

          post_auth ip_bans_path, @admin, params: { ip_ban: { ip_addr: "1.2.3.4", reason: "xyz", category: "" }}, as: :json
          assert_response 422
          assert_equal(["is not included in the list"], response.parsed_body.dig("errors", "category"))
        end
      end

      should "create a new ip ban and log a mod action" do
        assert_difference("IpBan.count", 1) do
          post_auth ip_bans_path, @admin, params: { ip_ban: { ip_addr: "1.2.3.4", reason: "xyz" }}, reauthenticate: true

          assert_response :redirect
        end

        assert_equal("ip_ban_create", ModAction.last&.category)
        assert_match(/created ip ban for 1\.2\.3\.4/, ModAction.last.description)
        assert_equal(IpBan.last, ModAction.last.subject)
        assert_equal(@admin, ModAction.last.creator)
      end

      should "not allow members to create ip bans" do
        assert_no_difference("IpBan.count") do
          post_auth ip_bans_path, create(:user), params: { ip_ban: { ip_addr: "1.2.3.4", reason: "xyz" }}, reauthenticate: true
          assert_response 403
        end
      end

      should "keep an invalid IP address after an error" do
        assert_no_difference("IpBan.count") do
          post_auth ip_bans_path, @admin, params: { ip_ban: { ip_addr: "1.2.3.400", reason: "spam" }}, reauthenticate: true
        end

        assert_response :success
        assert_select ".notice-error", text: /is invalid/
        assert_select "input[name='ip_ban[ip_addr]'][value='1.2.3.400']"
        assert_select "input[name='ip_ban[reason]'][value='spam']"
      end
    end

    context "index action" do
      setup do
        @subnet_ban = create(:ip_ban, ip_addr: "2.0.0.0/24", creator: @admin)
        @other_ban = create(:ip_ban, ip_addr: "1.2.3.4", reason: "malware")
      end

      should "render access denied for anonymous users" do
        get ip_bans_path
        assert_response 403
      end

      should "render for moderators but not for members" do
        get_auth ip_bans_path, create(:moderator_user), reauthenticate: true
        assert_response :success

        get_auth ip_bans_path, create(:user), reauthenticate: true
        assert_response 403
      end

      should "require moderators to confirm their password" do
        mod = create(:moderator_user)

        get_auth ip_bans_path, mod
        assert_redirected_to confirm_password_session_path(url: ip_bans_path)

        get_auth ip_bans_path(format: :json), mod
        assert_redirected_to confirm_password_session_path(url: ip_bans_path(format: :json))
      end

      should "not work with an API key" do
        mod = create(:moderator_user)
        api_key = create(:api_key, user: mod, permitted_ip_addresses: ["5.6.7.8"])

        get ip_bans_path(format: :json), headers: { REMOTE_ADDR: "5.6.7.8", HTTP_AUTHORIZATION: "Basic #{::Base64.strict_encode64("#{mod.name}:#{api_key.key}")}" }
        assert_redirected_to confirm_password_session_path(url: ip_bans_path(format: :json))
      end

      should "not return more than 100 IP bans per page" do
        attributes = @ip_ban.attributes.except("id", "ip_addr")
        IpBan.insert_all!(Array.new(100) { |n| { **attributes, ip_addr: "8.8.8.#{n}" } }) # rubocop:disable Rails/SkipsModelValidations

        get_auth ip_bans_path(limit: 1000), create(:moderator_user), as: :json, reauthenticate: true

        assert_response :success
        assert_equal(100, response.parsed_body.size)
      end

      should "be rate limited" do
        get_auth ip_bans_path(format: :json), create(:moderator_user), reauthenticate: true
        assert_response :success
        assert_rate_limit("ip_bans:index", per_minute: 6, burst: 60)
      end

      should "list the IP bans" do
        get_auth ip_bans_path, @admin, reauthenticate: true

        assert_response :success
        assert_select "td", text: /#{@ip_ban.ip_addr}/
      end

      should "show which bans are deleted and let them be undeleted" do
        as(@admin) { @other_ban.update!(is_deleted: true) }
        get_auth ip_bans_path, @admin, reauthenticate: true

        assert_response :success
        assert_select "#ip-ban-#{@other_ban.id} td", text: "Deleted"
        assert_select "#ip-ban-#{@other_ban.id} a[data-method='put'][href='#{ip_ban_path(@other_ban, ip_ban: { is_deleted: false })}']", text: "Undelete"
        assert_select "#ip-ban-#{@ip_ban.id} td", text: "Deleted", count: 0
        assert_select "#ip-ban-#{@ip_ban.id} a[data-method='put'][href='#{ip_ban_path(@ip_ban, ip_ban: { is_deleted: true })}']", text: "Delete"
      end

      should "ignore orders with Unicode characters" do
        get_auth ip_bans_path(search: { order: "created_at_deſc" }), @admin, reauthenticate: true
        assert_response :success
      end

      ip_bans = respond_to_search.as_user { @admin.tap { login_as(it, reauthenticate: true) } }
      should ip_bans.search_params.with { [@other_ban, @subnet_ban, @ip_ban] }
      should ip_bans.search_params(ip_addr: -> { @ip_ban.ip_addr }).with { @ip_ban }
      should ip_bans.search_params(reason_matches: "malware").with { @other_ban }
      should ip_bans.search_params(order: "created_at_asc").with { [@ip_ban, @subnet_ban, @other_ban] }

      should "list bans that were never hit last when ordering by the last hit" do
        @ip_ban.update!(last_hit_at: 1.day.ago)
        @subnet_ban.update!(last_hit_at: 1.hour.ago)

        get_auth ip_bans_path(search: { order: "last_hit_at" }), @admin, as: :json, reauthenticate: true
        assert_equal([@subnet_ban.id, @ip_ban.id, @other_ban.id], response.parsed_body.pluck("id"))

        get_auth ip_bans_path(search: { order: "last_hit_at_asc" }), @admin, as: :json, reauthenticate: true
        assert_equal([@ip_ban.id, @subnet_ban.id, @other_ban.id], response.parsed_body.pluck("id"))
      end

      should ip_bans.search_params(creator_name: -> { @admin.name }).with { @subnet_ban }
      should ip_bans.search_params(creator: { level: User::Levels::ADMIN }).with { @subnet_ban }
    end

    context "show action" do
      should "redirect for html" do
        get_auth ip_ban_path(@ip_ban), @admin, reauthenticate: true

        assert_redirected_to ip_bans_path(search: { id: @ip_ban.id })
      end

      should "require moderators to confirm their password" do
        get_auth ip_ban_path(@ip_ban, format: :json), create(:moderator_user)
        assert_redirected_to confirm_password_session_path(url: ip_ban_path(@ip_ban, format: :json))
      end

      should "render for json" do
        get_auth ip_ban_path(@ip_ban), @admin, as: :json, reauthenticate: true

        assert_response :success
        assert_equal(@ip_ban.id, response.parsed_body["id"])
        assert_rate_limit("ip_bans:show", per_minute: 6, burst: 60)
      end

      should "return 404 for an unauthorized user whether or not the IP ban exists" do
        get ip_ban_path(@ip_ban)
        assert_response 404

        get ip_ban_path(0)
        assert_response 404
      end
    end

    context "update action" do
      should "require moderators to confirm their password" do
        put_auth ip_ban_path(@ip_ban, ip_ban: { is_deleted: true }), create(:moderator_user)

        assert_redirected_to confirm_password_session_path(url: ip_ban_path(@ip_ban, ip_ban: { is_deleted: true }))
        assert_equal(false, @ip_ban.reload.is_deleted?)
      end

      should "mark an ip ban as deleted" do
        put_auth ip_ban_path(@ip_ban), @admin, params: { ip_ban: { is_deleted: true }}, reauthenticate: true
        assert_redirected_to ip_bans_path
        assert_equal(true, @ip_ban.reload.is_deleted)
        assert_equal("ip_ban_delete", ModAction.last.category)
        assert_match(/deleted ip ban for #{@ip_ban.ip_addr}/, ModAction.last.description)
        assert_equal(@ip_ban, ModAction.last.subject)
        assert_equal(@admin, ModAction.last.creator)
      end

      should "return an error for an unknown category" do
        put_auth ip_ban_path(@ip_ban), @admin, params: { ip_ban: { category: "bogus" }}, as: :json, reauthenticate: true

        assert_response 422
        assert_equal("full", @ip_ban.reload.category)
      end

      should "mark an ip ban as undeleted" do
        @ip_ban = create(:ip_ban, ip_addr: "5.6.7.8", is_deleted: true)
        put_auth ip_ban_path(@ip_ban), @admin, params: { ip_ban: { is_deleted: false }}, reauthenticate: true

        assert_redirected_to ip_bans_path
        assert_equal(false, @ip_ban.reload.is_deleted?)
        assert_equal("ip_ban_undelete", ModAction.last.category)
        assert_match(/undeleted ip ban for #{@ip_ban.ip_addr}/, ModAction.last.description)
        assert_equal(@ip_ban, ModAction.last.subject)
        assert_equal(@admin, ModAction.last.creator)
      end

      should "not allow members to update ip bans" do
        put_auth ip_ban_path(@ip_ban), create(:user), params: { ip_ban: { is_deleted: true }}, reauthenticate: true

        assert_response 404
        assert_equal(false, @ip_ban.reload.is_deleted?)
      end
    end
  end
end
