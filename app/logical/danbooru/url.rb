# frozen_string_literal: true

require_relative "domain"
require_relative "ip_address"

# A utility class representing a HTTP URL. A wrapper around Addressable::URI that adds
# extra utility methods. Anything dealing with URLs inside Danbooru should use this class
# instead of using `Addressable::URI` or the Ruby `URI` class directly,
#
# Source::URL is a subclass that adds further methods for parsing URLs from source sites,
# such as Twitter, Pixiv, etc.
#
# @example
#   url = Danbooru::URL.parse("https://cdn.donmai.us/original/d3/4e/d34e4cf0a437a5d65f8e82b7bcd02606.jpg")
#   url.path          # => "/original/d3/4e/d34e4cf0a437a5d65f8e82b7bcd02606.jpg"
#   url.path_segments # => ["original", "d3", "43", "d34e4cf0a437a5d65f8e82b7bcd02606.jpg"]
#   url.basename      # => "d34e4cf0a437a5d65f8e82b7bcd02606.jpg"
#   url.filename      # => "d34e4cf0a437a5d65f8e82b7bcd02606"
#   url.file_ext      # => "jpg"
#   url.host          # => "cdn.donmai.us"
#   url.domain        # => "donmai.us"
#   url.subdomain     # => "cdn"
#   url.site          # => "https://cdn.donmai.us"
#
#   url = Danbooru::URL.parse("https://danbooru.donmai.us/posts?tags=touhou")
#   url.params        # => { tags: "touhou" }
#   url.query         # => "tags=touhou"
#
# @see Source::URL
module Danbooru
  class URL
    extend Memoist

    class Error < StandardError; end

    # Longer URLs are rejected before parsing to avoid DoS attacks on the URL parser.
    MAX_LENGTH = 2000

    # Matches HTTP(S) URLs in plain text, leaving out punctuation at the end that's probably part of the sentence.
    #
    # "See (https://example.com/a), or <https://example.com/b>." => "https://example.com/a", "https://example.com/b"
    TEXT_URL_REGEX = %r{[hH][tT][tT][pP][sS]?://[^[:space:]]*[^[:space:]>)\],.;:]}

    # The original URL as a string.
    attr_reader :original_url #: String

    # The parsed and normalized URL.
    attr_reader :url #: Addressable::URI

    delegate :ip_based?, :scheme, :host, :hostname, :port, :site, :authority, :path, :query, :fragment, :user, :password, to: :url
    delegate :sld, :tld, :etld, to: :parsed_domain, allow_nil: true

    # Parse a string into a URL, or raise an exception if the string is not a valid HTTP or HTTPS URL.
    #
    # @rbs url: String | Danbooru::URL | URI::Generic | Addressable::URI | nil
    # @rbs schemes: Array[String] -- The list of allowed URL schemes.
    # @rbs return: void
    def initialize(url, schemes: %w[http https])
      @original_url = url.to_s
      raise Error, "URL is too long (maximum is #{MAX_LENGTH} characters)" if original_url.length > MAX_LENGTH

      if url.is_a?(Danbooru::URL)
        @url = url.url.dup # Reuse the already parsed URL, because parsing is slow.
      else
        @url = Addressable::URI.heuristic_parse(original_url, scheme: "https")

        @url.authority = @url.normalized_authority

        # Treat backslashes as slashes, like browsers do.
        @url.path = @url.path.tr("\\", "/") if @url.normalized_scheme.in?(%w[http https])

        # Decode percent-encoded paths. Leave percent-encoded if characters are invalid UTF-8 or nonprintable (spaces, control characters).
        @url.path = Danbooru::URL.unescape(@url.path, "/%?#\\")

        # Resolve `.` and `..` segments, like browsers do. "/a/../b/./c" => "/b/c"
        @url.path = Addressable::URI.normalize_path(@url.path)
        @url.path = @url.path.gsub(/[^[:graph:]]/) { |c| c.bytes.map { "%%%02X" % it }.join }
        @url.path = nil if @url.path == "/"
      end

      raise Error, "#{original_url} is not a #{schemes.map { "#{it}://" }.to_sentence(two_words_connector: " or ", last_word_connector: ", or ")} URL" if !@url.normalized_scheme.in?(schemes)
      raise Error, "#{host} is not a valid hostname" if parsed_domain.nil? && ip_address.nil? && @url.normalized_scheme.in?(%w[http https])
    rescue Addressable::URI::InvalidURIError => e
      raise Error, e
    end

    # Parse a string into a URL, or raise an exception if the string is not a valid HTTP or HTTPS URL.
    #
    #: (String | Danbooru::URL | URI::Generic | nil url, **untyped options) -> instance
    def self.parse!(url, **options)
      return url if url.is_a?(Danbooru::URL)

      new(url, **options)
    end

    # Parse a string into a URL, or return nil if the string is not a valid HTTP or HTTPS URL.
    #
    #: (String | Danbooru::URL | URI::Generic | nil url, **untyped options) -> instance?
    def self.parse(url, **options)
      parse!(url, **options)
    rescue Error
      nil
    end

    # Escape a string for use in an URL path or query parameter. Like `CGI.escape`, but leaves Unicode characters as Unicode.
    #
    # @example
    #   Danbooru::URL.escape("fate/stay_night") # => "fate%2Fstay_night"
    #   Danbooru::URL.escape("大丈夫?おっぱい揉む?") # => "大丈夫%3Fおっぱい揉む%3F"
    #   Danbooru::URL.escape("#ef - a tale#") # => "%23ef%20-%20a%20tale%23"
    #
    #   Danbooru::URL.escape("100%AB") # => "100%25AB"
    #
    # @rbs string: _ToS
    # @rbs return: String -- The escaped string
    def self.escape(string)
      Addressable::URI.encode_component(string.to_s, %r{[/\\?#&+%[:space:][:cntrl:]]}).force_encoding("UTF-8")
    end

    # Unescape percent-encoded characters in a string. Bytes that aren't valid UTF-8, like in Shift_JIS or EUC-KR URLs,
    # are left percent-encoded.
    #
    # @example
    #   Danbooru::URL.unescape("%E6%9D%B1%20%3F") # => "東 ?"
    #   Danbooru::URL.unescape("%82%A0") # => "%82%A0"
    #
    # @rbs string: _ToS -- The string to unescape.
    # @rbs leave_encoded: String -- Characters to leave percent-encoded.
    # @rbs return: String -- The unescaped string.
    def self.unescape(string, leave_encoded = "")
      unescaped = Addressable::URI.unencode_component(string.to_s, String, leave_encoded)
      return unescaped if unescaped.valid_encoding?

      unescaped.b.gsub(/[^[:ascii:]]/n) { |c| "%%%02X" % c.ord }.force_encoding("UTF-8")
    end

    # Normalize a URL to canonical form. Unescape percent-encoded characters that don't need to be escaped, escape the
    # ones that do, and convert to absolute URL if possible.
    #
    # @example
    #   Danbooru::URL.normalize("//example.com/%E6%9D%B1%E6%96%B9 project") # => "https://example.com/東方%20project"
    #
    # @rbs url: String -- The URL to normalize.
    # @rbs base_url: String? -- The base URL to resolve relative URLs against. If base URL is "https://example.com", then
    #   "/path" will become "https://example.com/path".
    # @rbs return: String? -- The URL in normalized form, or nil if the input string is not a valid URL.
    def self.normalize(url, base_url: nil)
      return nil if url.length > MAX_LENGTH

      url = "https:#{url}" if url.starts_with?("//")
      url = Addressable::URI.join(base_url, url).to_s if base_url.present? && url.starts_with?("/")

      parse(url)&.to_normalized_s
    end

    # The URL in unnormalized form.
    def to_s #: String
      original_url
    end

    # The URL in normalized form.
    def to_normalized_s #: String
      url.to_str
    end

    # The URL's path split into segments.
    def path_segments #: Array[String]
      path.split("/").compact_blank
    end

    # The URL's query parameters.
    def params #: ActiveSupport::HashWithIndifferentAccess[String, String?]
      # "a=1&b=x+y&c" => { "a" => "1", "b" => "x y", "c" => nil }
      query.to_s.split("&").compact_blank.to_h do |pair|
        key, value = pair.split("=", 2)
        [Danbooru::URL.unescape(key.to_s.tr("+", " ")), value && Danbooru::URL.unescape(value.tr("+", " "))]
      end.with_indifferent_access
    end

    # The name of the file with the file extension, or nil if not present.
    def basename #: String?
      path_segments.last
    end

    # The name of the file without the file extension, or nil if not present.
    def filename #: String?
      basename&.slice(/^(.*)\./, 1)
    end

    # The file extension (without the dot), or nil if not present.
    def file_ext #: String?
      basename&.slice(/\.([[:alnum:]]+)$/, 1)
    end

    # The username in a `http://username:password@example.com` URL.
    def http_user #: String?
      url.user
    end

    # Return a new URL with the components set to the given values. For example, return a new URL with the filename or
    # file extension set to different values.
    #
    # @rbs components: Hash[Symbol | String, untyped] -- The URL components to override (scheme, authority, userinfo,
    #   user, password, site, host, port, path, basename, filename, file_ext, query, params, or fragment).
    # @rbs return: instance -- The new URL.
    def with(components)
      components = components.dup.symbolize_keys

      if components.key?(:params)
        components[:query] = components.delete(:params).to_h.filter_map do |key, value|
          next if value.nil?
          next escaped_params[key.to_s] if value == params[key]

          "#{Danbooru::URL.escape(key)}=#{Danbooru::URL.escape(value)}"
        end.join("&").presence
      end

      if components.key?(:site)
        site = Danbooru::URL.parse!(components.delete(:site))
        components[:scheme] = site.scheme
        components[:authority] = site.authority
      end

      if components.key?(:file_ext)
        new_ext = components.delete(:file_ext)
        new_basename = [filename, new_ext].compact_blank.join(".")
        components[:path] = "/" + [*path_segments[0..-2], new_basename].compact_blank.join("/")
      end

      if components.key?(:filename)
        new_filename = components.delete(:filename)
        new_basename = [new_filename, file_ext].compact_blank.join(".")
        components[:path] = "/" + [*path_segments[0..-2], new_basename].compact_blank.join("/")
      end

      if components.key?(:basename)
        new_basename = components.delete(:basename)
        components[:path] = "/" + [*path_segments[0..-2], new_basename].compact_blank.join("/")
      end

      # Return the existing URL if none of the components are going to change. This is to avoid reparsing the URL if nothing will change.
      return self if components.none? { |name, value| send(name) != value }

      self.class.new(url.merge(components))
    end

    # Return a new URL with the given query params appended.
    #
    # @rbs **params: untyped -- The query params to append.
    # @rbs return: instance -- The new URL.
    def with_params(**params)
      with(params: self.params.merge(params))
    end

    # Return a new URL with the given components removed. For example, return a new URL with the path or query params removed.
    #
    # @rbs *components: Symbol | String -- The URL components to override (scheme, authority, userinfo, user, password,
    #   site, host, port, path, basename, filename, file_ext, query, params, or fragment).
    # @rbs return: instance -- The new URL.
    def without(*components)
      with(**components.index_with(nil))
    end

    # Return a new URL with the given query params removed.
    #
    # @rbs *names: Symbol | String -- The names of the query params to remove.
    # @rbs return: instance -- The new URL.
    def without_params(*names)
      with(params: params.without(*names))
    end

    # The subdomain of the URL, or nil if absent. For example, for "http://senpenbankashiki.hp.infoseek.co.jp" the
    # subdomain is "senpenbankashiki.hp".
    delegate :subdomain, to: :parsed_domain, allow_nil: true

    # The base-level domain of the URL, or nil if absent. For example, for "http://senpenbankashiki.hp.infoseek.co.jp"
    # the base domain is "infoseek.co.jp".
    delegate :domain, to: :parsed_domain, allow_nil: true

    # The domain name of the URL (a Danbooru::Domain), or nil if the URL doesn't have a domain.
    memoize def parsed_domain #: untyped
      Danbooru::Domain.parse(host) if host.present?
    end

    # The IP address of the URL (a Danbooru::IpAddress), if the URL's host is an IP address instead of a domain name.
    memoize def ip_address #: untyped
      Danbooru::IpAddress.parse(hostname) if hostname.present?
    end

    # Strict equality on unnormalized URLs. `Danbooru::URL.parse("https://google.com") == Danbooru::URL.parse("https://google.com/")` is false.
    #: (untyped other) -> bool
    def ==(other)
      self.class == other.class && to_s == other.to_s
    end

    # Case equality on normalized URLs. Allows comparisons with strings or regexps. `Danbooru::URL.parse("https://www.google.com") === "https://WWW.google.com/"` is true.
    #: (untyped other) -> bool
    def ===(other)
      case other
      when Regexp
        to_normalized_s.match?(other)
      when Danbooru::URL
        to_normalized_s == other.to_normalized_s
      else
        to_normalized_s == Danbooru::URL.parse(other.try(:to_str))&.to_normalized_s
      end
    end

    # Hash key equality.
    alias_method :eql?, :==

    # Hash the URL for when it's used as a hash key.
    def hash #: Integer
      [self.class, original_url].hash
    end

    private

    # The URL's query params as "name=value" strings, escaped from the URL's own text instead of from `params`. In
    # `params`, a literal "%AB" looks the same as a byte that isn't valid UTF-8 and was left percent-encoded, so
    # escaping `params` again would get one of them wrong.
    #
    # @example
    #   "q=a+%E6%9D%B1%25AB&sjis=%82%A0" => { "q" => "q=a%20東%25AB", "sjis" => "sjis=%82%A0" }
    #
    # @rbs return: Hash[String, String] -- The query params, keyed by their unescaped names.
    def escaped_params
      query.to_s.split("&").compact_blank.to_h do |pair|
        # Leave "%25" encoded, so that every "%" in the result starts a percent-encoded byte, and "%3D", so that a "=" in
        # the name doesn't end it.
        escaped_pair = pair.split("=", 2).map do |text|
          Addressable::URI.encode_component(Danbooru::URL.unescape(text.tr("+", " "), "%="), %r{[/?#&+[:space:][:cntrl:]]}).force_encoding("UTF-8")
        end

        [Danbooru::URL.unescape(pair.split("=", 2).first.tr("+", " ")), escaped_pair.join("=")]
      end
    end
  end
end
