# frozen_string_literal: true

# Looks up an IP's geolocation, network, and type (ISP, mobile, hosting, VPN, etc) from an IP intelligence provider.
#
# Each provider is a subclass. Use `IpIntelligence.for` to get the configured provider, which is set as a URL like
# "ipregistry://<key>" or "ipapi.is://<key>". Lookups are cached by IpGeolocation.find_or_lookup!.
#
# @example
#   IpIntelligence.for("1.1.1.1").attributes
#   IpIntelligence.for("1.1.1.1", provider: "ipapi.is://<key>").ip_type
class IpIntelligence
  extend Memoist

  PROVIDERS = {
    "null" => Null,
    "ipregistry" => IpRegistry,
    "ipapi.is" => IpApi,
  }.freeze

  attr_reader :ip_addr, :api_key

  # @rbs ip_addr: String | Danbooru::IpAddress -- The IP address to look up.
  # @rbs provider: String? -- The provider's URL. Defaults to the configured provider.
  # @rbs return: IpIntelligence -- The provider, or IpIntelligence::Null if the URL isn't a valid provider URL with a
  #   key.
  def self.for(ip_addr, provider: Danbooru.config.ip_intelligence_provider)
    klass, api_key = find_provider(provider)
    klass.new(ip_addr, api_key: api_key)
  end

  # @rbs provider: String? -- The provider's URL, e.g. "ipregistry://<key>".
  # @rbs return: [Class, String?] -- The provider's class and API key, or [IpIntelligence::Null, nil].
  def self.find_provider(provider)
    uri = URI.parse(provider.to_s)
    klass = PROVIDERS[uri.scheme]
    key = uri.host

    (klass && key.present?) ? [klass, key] : [Null, nil]
  rescue URI::InvalidURIError
    [Null, nil]
  end

  # @rbs ip_addr: String | Danbooru::IpAddress -- The IP address to look up.
  # @rbs api_key: String? -- The provider's API key.
  def initialize(ip_addr, api_key: nil)
    @ip_addr = Danbooru::IpAddress.new(ip_addr)
    @api_key = api_key
  end

  # Hide the API key. Inspecting doesn't fetch the response, so it doesn't use up lookup credits.
  def inspect
    ivars = (instance_variables - [:@api_key]).map { |name| "#{name}=#{instance_variable_get(name).inspect}" }
    "#<#{self.class.name} #{ivars.join(" ")}>"
  end

  # The response, normalized to the `ip_geolocations` columns (except `is_proxy`).
  def attributes #: Hash[untyped, untyped]
    {}
  end

  # The provider's raw API response, or an empty hash if the lookup failed or the IP is local.
  def response #: Hash[untyped, untyped]
    {}
  end

  # An allowlist of the response's fields to save in `ip_geolocations`.
  def saved_response #: Hash[untyped, untyped]
    {}
  end

  # One of IpGeolocation's `ip_type` values, e.g. "isp" or "vpn", or nil if unknown.
  def ip_type #: String?
    nil
  end

  # True for hosting, proxy, VPN, relay, and Tor IPs. False if the type is unknown.
  def proxy? #: bool
    ip_type.in?(%w[hosting proxy residential_proxy vpn relay tor])
  end

  private

  # Keep only the given fields, so new fields from the provider aren't saved without us deciding to. Fields are given
  # like strong params: `["ip", { "location" => ["city", "country"] }]`.
  #
  # @rbs hash: Hash[untyped, untyped] -- The response, or part of it.
  # @rbs fields: Array[String | Array[untyped] | Hash[untyped, untyped]] -- The fields to keep. Nested arrays are
  #   flattened.
  # @rbs return: Hash[untyped, untyped] -- The response with only the given fields.
  def slice_fields(hash, fields)
    fields.flatten.flat_map { |field| field.is_a?(Hash) ? field.to_a : [[field, nil]] }.filter_map do |key, subfields|
      next unless hash.key?(key)

      value = hash[key]
      value = slice_fields(value, subfields) if subfields && value.is_a?(Hash)
      [key, value]
    end.to_h.with_indifferent_access
  end
end
