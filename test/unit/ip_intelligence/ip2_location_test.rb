require "test_helper"

class IpIntelligence::Ip2LocationTest < ActiveSupport::TestCase
  def mock_ip2location(ip_addr, status: 200, **response)
    mock_request("https://api.ip2location.io/?ip=#{ip_addr}", status: status, body: response.to_json)
  end

  def proxy(**flags)
    {
      proxy_type: "-", provider: "-", is_vpn: false, is_tor: false, is_data_center: false, is_public_proxy: false, is_web_proxy: false,
      is_residential_proxy: false, is_consumer_privacy_network: false, is_enterprise_private_network: false, is_bogon: false, **flags,
    }
  end

  def ip_type(**response)
    mock_ip2location("45.83.91.1", is_proxy: false, **response)
    IpIntelligence.for("45.83.91.1", provider: "ip2location.io://ip2location-key").ip_type
  end

  context "IpIntelligence::Ip2Location:" do
    context "for an IP looked up on the free plan" do
      setup do
        mock_ip2location(
          "8.8.8.8",
          ip: "8.8.8.8", country_code: "US", country_name: "United States of America", region_name: "California",
          city_name: "Mountain View", latitude: 37.38605, longitude: -122.08385, zip_code: "94043", time_zone: "-08:00",
          asn: "15169", as: "Google LLC", is_proxy: false,
        )
        @ip = IpIntelligence.for("8.8.8.8", provider: "ip2location.io://ip2location-key")
      end

      should "return the IP's information" do
        assert_equal("ip2location", @ip.attributes[:provider])
        assert_equal(15_169, @ip.attributes[:asn])
        assert_equal(37.38605, @ip.attributes[:latitude])
        assert_equal(-122.08385, @ip.attributes[:longitude])
        assert_equal("Google LLC", @ip.attributes[:organization])
        assert_equal("US", @ip.attributes[:country])
        assert_equal("California", @ip.attributes[:region])
        assert_equal("Mountain View", @ip.attributes[:city])
        assert_nil(@ip.attributes[:network])
        assert_nil(@ip.attributes[:continent])
        assert_nil(@ip.attributes[:carrier])
      end

      should "not save the UTC offset as the time zone" do
        assert_nil(@ip.attributes[:time_zone])
      end

      should "have no IP type" do
        assert_nil(@ip.ip_type)
        assert_equal(false, @ip.proxy?)
      end
    end

    context "for a mobile IP looked up on the Security plan" do
      setup do
        mock_ip2location(
          "2a01:e35:2f22:e3d0::1",
          ip: "2a01:e35:2f22:e3d0::1", country_code: "FR", region_name: "Ile-de-France", city_name: "Paris",
          latitude: 48.85341, longitude: 2.3488, asn: "12322", as: "Free SAS", isp: "Free SAS", mobile_brand: "Free",
          usage_type: "ISP/MOB", is_proxy: false,
          as_info: { as_number: "12322", as_name: "Free SAS", as_cidr: "2a01:e00::/26" },
          continent: { name: "Europe", code: "EU" },
          time_zone_info: { olson: "Europe/Paris", current_time: "2026-12-12T03:00:00+01:00", sunrise: "08:35" },
          proxy: proxy,
        )
        @ip = IpIntelligence.for("2a01:e35:2f22:e3d0::1", provider: "ip2location.io://ip2location-key")
      end

      should "return the IP's information" do
        assert_equal("2a01:e00::/26", @ip.attributes[:network])
        assert_equal("Europe/Paris", @ip.attributes[:time_zone])
        assert_equal("EU", @ip.attributes[:continent])
        assert_equal("Free", @ip.attributes[:carrier])
      end

      should "be a mobile IP, with the carrier as the operator" do
        assert_equal("mobile", @ip.ip_type)
        assert_equal("Free", @ip.attributes[:operator])
      end
    end

    should "return the most specific IP type when several flags are set" do
      assert_equal("tor", ip_type(proxy: proxy(is_tor: true, is_vpn: true, is_data_center: true)))
      assert_equal("relay", ip_type(proxy: proxy(is_consumer_privacy_network: true, is_vpn: true)))
      assert_equal("vpn", ip_type(proxy: proxy(is_vpn: true, is_public_proxy: true, is_data_center: true)))
      assert_equal("residential_proxy", ip_type(proxy: proxy(is_residential_proxy: true, is_public_proxy: true)))
      assert_equal("proxy", ip_type(proxy: proxy(is_web_proxy: true, is_data_center: true)))
      assert_equal("hosting", ip_type(proxy: proxy(is_data_center: true), usage_type: "ISP"))
      assert_equal("mobile", ip_type(usage_type: "ISP/MOB"))
    end

    should "count the free plan's is_proxy flag as a proxy" do
      assert_equal("proxy", ip_type(is_proxy: true))
      assert_equal(true, IpIntelligence.for("45.83.91.1", provider: "ip2location.io://ip2location-key").proxy?)
    end

    should "use the proxy object instead of the is_proxy flag when it's returned" do
      assert_equal("hosting", ip_type(is_proxy: true, proxy: proxy(is_data_center: true, proxy_type: "DCH")))
      assert_nil(ip_type(is_proxy: true, proxy: proxy))
    end

    should "return the usage type for IPs with no proxy flags" do
      assert_equal("hosting", ip_type(usage_type: "DCH"))
      assert_equal("isp", ip_type(usage_type: "ISP"))
      assert_equal("business", ip_type(usage_type: "COM"))
      assert_equal("education", ip_type(usage_type: "EDU"))
      assert_equal("government", ip_type(usage_type: "GOV"))
      assert_equal("government", ip_type(usage_type: "MIL"))
    end

    should "return no IP type for unknown usage types or flags that don't say what the IP is" do
      assert_nil(ip_type(usage_type: "CDN"))
      assert_nil(ip_type(usage_type: "-"))
      assert_nil(ip_type(proxy: proxy(is_bogon: true, is_enterprise_private_network: true)))
      assert_nil(ip_type(proxy: proxy(is_vpn: "true")))
      assert_nil(ip_type(is_proxy: "true"))
      assert_nil(ip_type)
    end

    should "use the VPN provider as the operator" do
      mock_ip2location("45.83.91.1", is_proxy: true, proxy: proxy(is_vpn: true, is_data_center: true, provider: "NordVPN"))
      mock_ip2location("45.83.91.2", is_proxy: true, proxy: proxy(is_data_center: true, provider: "DigitalOcean"))
      mock_ip2location("45.83.91.3", is_proxy: true, proxy: proxy(is_vpn: true, provider: "-"))
      mock_ip2location("45.83.91.4", is_proxy: true, proxy: proxy(is_vpn: true, provider: 123))

      assert_equal("NordVPN", IpIntelligence.for("45.83.91.1", provider: "ip2location.io://ip2location-key").attributes[:operator])
      assert_nil(IpIntelligence.for("45.83.91.2", provider: "ip2location.io://ip2location-key").attributes[:operator])
      assert_nil(IpIntelligence.for("45.83.91.3", provider: "ip2location.io://ip2location-key").attributes[:operator])
      assert_nil(IpIntelligence.for("45.83.91.4", provider: "ip2location.io://ip2location-key").attributes[:operator])
    end

    should "treat '-' as no value" do
      mock_ip2location("45.83.91.9", ip: "45.83.91.9", country_code: "-", region_name: "-", city_name: "-", asn: "-", as: "-", is_proxy: false)
      ip = IpIntelligence.for("45.83.91.9", provider: "ip2location.io://ip2location-key")

      assert_nil(ip.attributes[:country])
      assert_nil(ip.attributes[:region])
      assert_nil(ip.attributes[:city])
      assert_nil(ip.attributes[:asn])
      assert_nil(ip.attributes[:organization])
    end

    should "save only information about the IP itself" do
      mock_ip2location(
        "8.8.8.8",
        ip: "8.8.8.8", country_code: "US", region_name: "California", city_name: "Mountain View", latitude: 37.38605,
        longitude: -122.08385, zip_code: "94043", time_zone: "-08:00", asn: "15169", as: "Google LLC", usage_type: "DCH",
        is_proxy: false, weather_station_code: "USCA0746", ads_category: "622",
        as_info: { as_number: "15169", as_cidr: "8.8.8.0/24" },
        country: { name: "United States of America", currency: { code: "USD" }, population: 339_665_118 },
        time_zone_info: { olson: "America/Los_Angeles", current_time: "2026-12-11T11:00:00-08:00", sunrise: "07:10" },
        proxy: proxy(is_data_center: true, proxy_type: "DCH"),
        new_field: "value",
      )
      ip = IpIntelligence.for("8.8.8.8", provider: "ip2location.io://ip2location-key")
      response = ip.saved_response

      assert_equal(%w[as as_info asn city_name country_code ip is_proxy latitude longitude proxy region_name usage_type zip_code], response.keys.sort)
      assert_equal("8.8.8.0/24", response.dig(:as_info, :as_cidr))
      assert_equal(true, response.dig(:proxy, :is_data_center))
      assert_equal("America/Los_Angeles", ip.attributes[:time_zone])
    end

    should "return no information when the request fails" do
      mock_ip2location("1.1.1.1", status: 401, error: { error_code: 10_000, error_message: "Invalid API key." })
      ip = IpIntelligence.for("1.1.1.1", provider: "ip2location.io://ip2location-key")

      assert_equal({}, ip.response)
      assert_nil(ip.ip_type)
    end
  end
end
