# frozen_string_literal: true

# An IP intelligence provider for https://www.ip2location.io.
#
# Every plan returns the location, the ASN, and an `is_proxy` flag. On the free plans that flag only covers public
# proxies. The usage type, mobile carrier, continent, Olson time zone, and the `proxy` object with the VPN, Tor,
# residential proxy, and data center flags are only returned on the paid plans that include them.
#
# @see https://www.ip2location.io/ip2location-documentation
class IpIntelligence::Ip2Location < IpIntelligence
  # The key goes in a header instead of a GET param to keep it out of URLs and logs.
  memoize def response
    http_response = Danbooru::Http.headers(Authorization: "Bearer #{api_key}").get("https://api.ip2location.io/?ip=#{ip_addr}")
    json = http_response.to_s.parse_json if http_response.status == 200
    json.is_a?(Hash) ? json.with_indifferent_access : {}
  end

  def attributes
    {
      provider: "ip2location",
      ip_type: ip_type,
      operator: operator,
      network: response.dig(:as_info, :as_cidr),
      asn: response[:asn].to_s.match?(/\A\d+\z/) ? response[:asn].to_i : nil,
      latitude: response[:latitude],
      longitude: response[:longitude],
      organization: present_value(response[:as]) || present_value(response[:isp]),
      time_zone: response.dig(:time_zone_info, :olson),
      continent: response.dig(:continent, :code),
      country: present_value(response[:country_code]),
      region: present_value(response[:region_name]),
      city: present_value(response[:city_name]),
      carrier: carrier,
    }
  end

  # The most specific type wins. The proxy flags come from the `proxy` object on the Security plan. Without it, only the
  # top-level `is_proxy` flag is used, which on the free plans covers public proxies. Otherwise the usage type says what
  # the network is.
  def ip_type
    proxy = response[:proxy].is_a?(Hash) ? response[:proxy].select { |_, value| value == true }.keys : []
    usage_types = response[:usage_type].to_s.split("/")

    if proxy.include?("is_tor")
      "tor"
    elsif proxy.include?("is_consumer_privacy_network")
      "relay"
    elsif proxy.include?("is_vpn")
      "vpn"
    elsif proxy.include?("is_residential_proxy")
      "residential_proxy"
    elsif proxy.intersect?(%w[is_public_proxy is_web_proxy]) || (!response.key?(:proxy) && response[:is_proxy] == true)
      "proxy"
    elsif proxy.include?("is_data_center") || usage_types.include?("DCH")
      "hosting"
    elsif usage_types.include?("MOB")
      "mobile"
    elsif usage_types.include?("ISP")
      "isp"
    elsif usage_types.include?("COM")
      "business"
    elsif usage_types.include?("EDU")
      "education"
    elsif usage_types.intersect?(%w[GOV MIL])
      "government"
    end
  end

  # Leave out fields that change on every request (current time, sunrise), country-wide fields (currency, language,
  # country details), weather stations, ads categories, and the time zones (already a column).
  def saved_response
    slice_fields(response, [
      %w[ip country_code region_name district city_name latitude longitude zip_code asn as isp domain net_speed mcc mnc mobile_brand usage_type address_type is_proxy fraud_score],
      { "as_info" => %w[as_number as_name as_domain as_usage_type as_cidr] },
      { "continent" => %w[code name] },
      { "region" => %w[code name] },
      { "proxy" => %w[last_seen proxy_type threat provider is_vpn is_tor is_data_center is_public_proxy is_web_proxy is_web_crawler is_residential_proxy is_consumer_privacy_network is_enterprise_private_network is_spammer is_scanner is_botnet is_bogon] },
    ])
  end

  private

  # @return [String, nil] The VPN service for VPN IPs, or the carrier for mobile IPs. Hosting companies are already in
  #   `organization`.
  def operator
    if ip_type == "vpn"
      present_value(response.dig(:proxy, :provider))
    elsif ip_type == "mobile"
      carrier
    end
  end

  def carrier
    present_value(response[:mobile_brand])
  end

  # IP2Location.io uses "-" for fields it has no value for.
  def present_value(value)
    value if value.is_a?(String) && value.present? && value != "-"
  end
end
