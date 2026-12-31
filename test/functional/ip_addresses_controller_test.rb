require "test_helper"

class IpAddressesControllerTest < ActionDispatch::IntegrationTest
  context "The IP addresses controller" do
    setup do
      @mod = create(:mod_user, last_ip_addr: "1.2.3.4")
      @user = create(:user, last_ip_addr: "5.6.7.8")
    end

    context "show action" do
      should "be visible to mods" do
        get_auth ip_address_path("1.2.3.4"), @mod

        assert_response :success
        assert_select "h1", text: "IP Address: 1.2.3.4"
      end

      should "say whether the IP is banned" do
        create(:ip_ban, ip_addr: "8.8.8.8")

        get_auth ip_address_path("8.8.8.8"), @mod
        assert_response :success
        assert_select "tr", text: /IP Banned\?[[:space:]]+Yes/

        get_auth ip_address_path("1.2.3.4"), @mod
        assert_response :success
        assert_select "tr", text: /IP Banned\?[[:space:]]+No/
      end

      should "not be visible to members" do
        get_auth ip_address_path("1.2.3.4"), @user
        assert_response 403
      end

      should "be rate limited" do
        get_auth ip_address_path("1.2.3.4"), @mod
        assert_response :success
        assert_rate_limit("ip_addresses:show", per_minute: 6, burst: 30)
      end

      should "return 404 for an invalid IP address" do
        get_auth ip_address_path("abc"), @mod
        assert_response 404
      end

      should "return 403 for an invalid IP address to non-mods" do
        get ip_address_path("abc")
        assert_response 403

        get_auth ip_address_path("abc"), @user
        assert_response 403
      end

      should "show the saved IP information without looking up the IP again" do
        Danbooru.config.stubs(:ip_intelligence_provider).returns("ipregistry://ipregistry-key")
        create(:ip_geolocation, ip_addr: "1.2.3.4", city: "Springfield", ip_type: "vpn", operator: "NordVPN", checked_at: 1.day.ago, response: { "hostname" => "host.example.com" })
        Danbooru::Http.any_instance.expects(:get).never

        get_auth ip_address_path("1.2.3.4"), @mod

        assert_response :success
        assert_select "td", text: /Springfield/
        assert_select "td", text: /VPN[[:space:]]+\(NordVPN\)/
        assert_select "pre", text: /host\.example\.com/
      end

      should "return the saved IP information in the API" do
        Danbooru.config.stubs(:ip_intelligence_provider).returns("ipregistry://ipregistry-key")
        create(:ip_geolocation, ip_addr: "1.2.3.4", city: "Springfield", checked_at: 1.day.ago)
        Danbooru::Http.any_instance.expects(:get).never

        get_auth ip_address_path("1.2.3.4", format: :json), @mod

        assert_response :success
        assert_equal("1.2.3.4", response.parsed_body["ip_addr"])
        assert_equal("Springfield", response.parsed_body["city"])
      end

      should "return a single field of an IP address in the API" do
        Danbooru.config.stubs(:ip_intelligence_provider).returns("ipregistry://ipregistry-key")
        create(:ip_geolocation, ip_addr: "1.2.3.4", city: "Springfield", checked_at: 1.day.ago)
        Danbooru::Http.any_instance.expects(:get).never

        get_auth ip_address_path("1.2.3.4", format: :json, only: "city"), @mod

        assert_response :success
        assert_equal({ "city" => "Springfield" }, response.parsed_body)
      end

      should "link to the ban of a banned address" do
        ip_ban = create(:ip_ban, ip_addr: "8.8.8.8")

        get_auth ip_address_path("8.8.8.8"), @mod
        assert_response :success
        link = css_select("a[href^='/ip_bans?']").sole["href"]

        get_auth link, @mod, reauthenticate: true
        assert_response :success
        assert_select "a[href='#{ip_ban_path(ip_ban, ip_ban: { is_deleted: true })}']"
      end

      should "work for a subnet" do
        get_auth "/ip_addresses/1.2.3.0%2F24", @mod
        assert_response :success
        assert_select "h1", text: "IP Address: 1.2.3.0/24"

        get_auth "/ip_addresses/1.2.3.0/24.json", @mod
        assert_response :success
        assert_equal("application/json", response.media_type)
      end

      should "work for a Tor address" do
        get_auth ip_address_path("2405:8100:8000::1"), @mod

        assert_response :success
        assert_select "h1", text: "IP Address: 2405:8100:8000::1"
      end
    end
  end
end
