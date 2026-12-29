require "test_helper"

class IpGeolocationsControllerTest < ActionDispatch::IntegrationTest
  context "The ip geolocations controller" do
    context "index action" do
      should "render for a moderator" do
        get_auth ip_geolocations_path, create(:moderator_user), reauthenticate: true
        assert_response :success
      end

      should "show IP types by name" do
        create(:ip_geolocation, ip_type: "residential_proxy")
        create(:ip_geolocation, ip_type: "isp")

        get_auth ip_geolocations_path, create(:moderator_user), reauthenticate: true

        assert_response :success
        assert_select "td", text: "Residential proxy"
        assert_select "td", text: "ISP"
        assert_select "select[name='search[ip_type]'] option[value='residential_proxy']", text: "Residential proxy"
      end

      should "fail for a normal user" do
        get_auth ip_geolocations_path, create(:user), reauthenticate: true
        assert_response 403
      end

      should "fail for an anonymous user" do
        get ip_geolocations_path
        assert_response 403
      end

      should "require moderators to confirm their password" do
        mod = create(:moderator_user)

        get_auth ip_geolocations_path, mod
        assert_redirected_to confirm_password_session_path(url: ip_geolocations_path)

        get_auth ip_geolocations_path(format: :json), mod
        assert_redirected_to confirm_password_session_path(url: ip_geolocations_path(format: :json))
      end

      should "not work with an API key" do
        mod = create(:moderator_user)
        api_key = create(:api_key, user: mod, permitted_ip_addresses: ["5.6.7.8"])

        get ip_geolocations_path(format: :json), headers: { REMOTE_ADDR: "5.6.7.8", HTTP_AUTHORIZATION: "Basic #{::Base64.strict_encode64("#{mod.name}:#{api_key.key}")}" }
        assert_redirected_to confirm_password_session_path(url: ip_geolocations_path(format: :json))
      end

      should "not return more than 100 IPs per page" do
        attributes = create(:ip_geolocation).attributes.except("id", "ip_addr")
        IpGeolocation.insert_all!(Array.new(100) { |n| { **attributes, ip_addr: "8.8.8.#{n}" } }) # rubocop:disable Rails/SkipsModelValidations

        get_auth ip_geolocations_path(limit: 1000), create(:moderator_user), as: :json, reauthenticate: true

        assert_response :success
        assert_equal(100, response.parsed_body.size)
      end

      should "be rate limited" do
        get_auth ip_geolocations_path(format: :json), create(:moderator_user), reauthenticate: true
        assert_response :success
        assert_rate_limit("ip_geolocations:index", per_minute: 6, burst: 30)
      end

      should "search by provider, IP type, operator, and last checked date" do
        mod = create(:moderator_user)
        vpn = create(:ip_geolocation, provider: "ipapi", ip_type: "vpn", operator: "NordVPN", is_proxy: true, checked_at: 1.day.ago)
        mobile = create(:ip_geolocation, provider: "ipregistry", ip_type: "mobile", checked_at: 30.days.ago)

        get_auth ip_geolocations_path(format: :json, search: { provider: "ipapi" }), mod, reauthenticate: true
        assert_equal([vpn.id], response.parsed_body.pluck("id"))

        get_auth ip_geolocations_path(format: :json, search: { ip_type: "vpn" }), mod, reauthenticate: true
        assert_equal([vpn.id], response.parsed_body.pluck("id"))

        get_auth ip_geolocations_path(format: :json, search: { ip_type: "mobile" }), mod, reauthenticate: true
        assert_equal([mobile.id], response.parsed_body.pluck("id"))

        get_auth ip_geolocations_path(format: :json, search: { operator: "NordVPN" }), mod, reauthenticate: true
        assert_equal([vpn.id], response.parsed_body.pluck("id"))

        get_auth ip_geolocations_path(format: :json, search: { checked_at: "<#{7.days.ago.iso8601}" }), mod, reauthenticate: true
        assert_equal([mobile.id], response.parsed_body.pluck("id"))
      end
    end
  end
end
