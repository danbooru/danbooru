require "test_helper"

class IpBansControllerTest < ActionDispatch::IntegrationTest
  context "The ip bans controller" do
    setup do
      @admin = create(:admin_user)
      @ip_ban = create(:ip_ban)
    end

    context "new action" do
      should "render" do
        get_auth new_ip_ban_path, @admin

        assert_response :success
        assert_select "input[name='ip_ban[ip_addr]']"
      end

      should "render with an unknown category" do
        get_auth new_ip_ban_path, @admin, params: { ip_ban: { category: "bogus" }}
        assert_response :success
      end
    end

    context "create action" do
      should "return an error for a missing reason" do
        assert_no_difference("IpBan.count") do
          post_auth ip_bans_path, @admin, params: { ip_ban: { ip_addr: "1.2.3.4" }}, as: :json
        end

        assert_response 422
      end

      should "return an error for an unknown category" do
        assert_no_difference("IpBan.count") do
          post_auth ip_bans_path, @admin, params: { ip_ban: { ip_addr: "1.2.3.4", reason: "xyz", category: "bogus" }}, as: :json
        end

        assert_response 422
      end

      should "create a new ip ban and log a mod action" do
        assert_difference("IpBan.count", 1) do
          post_auth ip_bans_path, @admin, params: { ip_ban: { ip_addr: "1.2.3.4", reason: "xyz" }}

          assert_response :redirect
        end

        assert_equal("ip_ban_create", ModAction.last&.category)
        assert_match(/created ip ban for 1\.2\.3\.4/, ModAction.last.description)
        assert_equal(IpBan.last, ModAction.last.subject)
        assert_equal(@admin, ModAction.last.creator)
      end

      should "not allow members to create ip bans" do
        assert_no_difference("IpBan.count") do
          post_auth ip_bans_path, create(:user), params: { ip_ban: { ip_addr: "1.2.3.4", reason: "xyz" }}
          assert_response 403
        end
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
        get_auth ip_bans_path, create(:moderator_user)
        assert_response :success

        get_auth ip_bans_path, create(:user)
        assert_response 403
      end

      should "list the IP bans" do
        get_auth ip_bans_path, @admin

        assert_response :success
        assert_select "td", text: /#{@ip_ban.ip_addr}/
      end

      should "show which bans are deleted and let them be undeleted" do
        as(@admin) { @other_ban.update!(is_deleted: true) }
        get_auth ip_bans_path, @admin

        assert_response :success
        assert_select "#ip-ban-#{@other_ban.id} td", text: "Deleted"
        assert_select "#ip-ban-#{@other_ban.id} a[data-params='ip_ban[is_deleted]=false']", text: "Undelete"
        assert_select "#ip-ban-#{@ip_ban.id} td", text: "Deleted", count: 0
        assert_select "#ip-ban-#{@ip_ban.id} a[data-params='ip_ban[is_deleted]=true']", text: "Delete"
      end

      should "ignore orders with Unicode characters" do
        get_auth ip_bans_path(search: { order: "created_at_deſc" }), @admin
        assert_response :success
      end

      ip_bans = respond_to_search.as_user { @admin }
      should ip_bans.search_params.with { [@other_ban, @subnet_ban, @ip_ban] }
      should ip_bans.search_params(ip_addr: -> { @ip_ban.ip_addr }).with { @ip_ban }
      should ip_bans.search_params(reason_matches: "malware").with { @other_ban }
      should ip_bans.search_params(order: "created_at_asc").with { [@ip_ban, @subnet_ban, @other_ban] }

      should "list bans that were never hit last when ordering by the last hit" do
        @ip_ban.update!(last_hit_at: 1.day.ago)
        @subnet_ban.update!(last_hit_at: 1.hour.ago)

        get_auth ip_bans_path(search: { order: "last_hit_at" }), @admin, as: :json
        assert_equal([@subnet_ban.id, @ip_ban.id, @other_ban.id], response.parsed_body.pluck("id"))

        get_auth ip_bans_path(search: { order: "last_hit_at_asc" }), @admin, as: :json
        assert_equal([@ip_ban.id, @subnet_ban.id, @other_ban.id], response.parsed_body.pluck("id"))
      end

      should ip_bans.search_params(creator_name: -> { @admin.name }).with { @subnet_ban }
      should ip_bans.search_params(creator: { level: User::Levels::ADMIN }).with { @subnet_ban }
    end

    context "show action" do
      should "redirect for html" do
        get_auth ip_ban_path(@ip_ban), @admin

        assert_redirected_to ip_bans_path(search: { id: @ip_ban.id })
      end

      should "render for json" do
        get_auth ip_ban_path(@ip_ban), @admin, as: :json

        assert_response :success
        assert_equal(@ip_ban.id, response.parsed_body["id"])
      end

      should "render 403 for an unauthorized user" do
        get ip_ban_path(@ip_ban)

        assert_response 403
      end
    end

    context "update action" do
      should "mark an ip ban as deleted" do
        put_auth ip_ban_path(@ip_ban), @admin, params: { ip_ban: { is_deleted: true }, format: "js" }
        assert_response :success
        assert_equal(true, @ip_ban.reload.is_deleted)
        assert_equal("ip_ban_delete", ModAction.last.category)
        assert_match(/deleted ip ban for #{@ip_ban.ip_addr}/, ModAction.last.description)
        assert_equal(@ip_ban, ModAction.last.subject)
        assert_equal(@admin, ModAction.last.creator)
      end

      should "return an error for an unknown category" do
        put_auth ip_ban_path(@ip_ban), @admin, params: { ip_ban: { category: "bogus" }}, as: :json

        assert_response 422
        assert_equal("full", @ip_ban.reload.category)
      end

      should "mark an ip ban as undeleted" do
        @ip_ban = create(:ip_ban, ip_addr: "5.6.7.8", is_deleted: true)
        put_auth ip_ban_path(@ip_ban), @admin, params: { ip_ban: { is_deleted: false }, format: "js" }

        assert_response :success
        assert_equal(false, @ip_ban.reload.is_deleted?)
        assert_equal("ip_ban_undelete", ModAction.last.category)
        assert_match(/undeleted ip ban for #{@ip_ban.ip_addr}/, ModAction.last.description)
        assert_equal(@ip_ban, ModAction.last.subject)
        assert_equal(@admin, ModAction.last.creator)
      end

      should "not allow members to update ip bans" do
        put_auth ip_ban_path(@ip_ban), create(:user), params: { ip_ban: { is_deleted: true }}

        assert_response 403
        assert_equal(false, @ip_ban.reload.is_deleted?)
      end
    end
  end
end
