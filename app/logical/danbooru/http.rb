# frozen_string_literal: true

# The HTTP client used by Danbooru for all outgoing HTTP requests. A wrapper
# around the Faraday gem that adds some helper methods and custom behavior:
#
# * Redirects are automatically followed
# * Referers are automatically spoofed
# * Cookies are automatically remembered
# * Requests can be cached
# * Rate limited requests can be automatically retried
# * HTML and JSON responses are automatically parsed
# * Sites using Cloudflare Polish are automatically bypassed
# * SSRF attempts are blocked
#
# Things like following redirects and caching are done by Faraday middleware (see {Middleware}), enabled with {#use}.
# Each request builds a Faraday connection from the client's middleware, so changing a client never affects its copies.
#
# @example
#   http = Danbooru::Http.new
#   response = http.get("https://danbooru.donmai.us/posts.json")
#   json = response.parse
#
module Danbooru
  class Http
    class Error < StandardError
      attr_reader :response #: Response?

      #: (?String? message, ?response: Response?) -> void
      def initialize(message = nil, response: nil)
        super(message)
        @response = response
      end
    end

    class DownloadError < Error; end
    class FileTooLargeError < Error; end
    class DecompressionError < Error; end
    class ParseError < StandardError; end

    # A Faraday params encoder that sends the query string as it is in the URL. Faraday's own encoders parse the query
    # string and build it again, which changes it, for example by dropping repeated params.
    module RawQueryEncoder
      #: (String? query) -> Hash[String, nil]
      def self.decode(query)
        query.blank? ? {} : { query => nil }
      end

      #: (Hash[String, nil] params) -> String
      def self.encode(params)
        params.keys.join("&")
      end
    end

    MIDDLEWARE = {
      cache: Cache,
      logger: Logger,
      redirector: Redirector,
      retriable: Retriable,
      session: Session,
      spoof_referrer: SpoofReferrer,
      unpolish_cloudflare: UnpolishCloudflare,
    }.freeze

    DEFAULT_USER_AGENT = "Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:108.0) Gecko/20100101 Firefox/108.0"

    DEFAULT_MAX_SIZE = 10.megabytes # The max size of response bodies, after decompression. Media downloads use a larger limit.
    DEFAULT_TIMEOUT = 20
    MAX_REDIRECTS = 5

    # The fake status codes returned when a request raises an exception. Ordered from most to least specific.
    ERROR_STATUSES = {
      Faraday::SSLError => 590,
      ValidatingSocket::ProhibitedIpError => 591,
      FileTooLargeError => 595,
      DecompressionError => 599,
      Redirector::Error => 596,
      Faraday::TimeoutError => 597,
      Faraday::ConnectionFailed => 598,
      Resolv::ResolvError => 598,
      Faraday::Error => 599,
      HTTP::Error => 599,
    }.freeze

    # The enabled middleware and their options, by name, outermost first.
    attr_reader :middleware #: Hash[Symbol, Hash[Symbol, untyped]]

    class << self
      delegate :get, :head, :put, :post, :delete, :parsed_get, :parsed_post, :redirect_url, :cache, :follow, :max_size, :timeout, :auth, :basic_auth, :headers, :cookies, :use, :proxy, :public_only, :download_media, to: :new
    end

    # The default HTTP client for requests to external websites. This includes API calls to external services, fetching source data, and downloading images.
    def self.external #: Danbooru::Http
      if Danbooru.config.http_proxy.present?
        # XXX The `proxy` option is incompatible with the `public_only` option. When using a proxy, the proxy itself
        # should be configured to block HTTP requests to IPs on the local network.
        new.proxy.headers("User-Agent": DEFAULT_USER_AGENT)
      else
        new.public_only.headers("User-Agent": DEFAULT_USER_AGENT)
      end
    end

    # The default HTTP client for API calls to internal services controlled by Danbooru.
    def self.internal #: Danbooru::Http
      new.headers("User-Agent": "#{Danbooru.config.canonical_app_name}/#{Rails.application.config.x.git_hash}")
    end

    # Percent-encode special characters in the URI, so that it's a valid URI that can be sent as is. Characters that are
    # already percent-encoded are left alone. Unicode characters aren't normalized, because servers treat differently
    # encoded paths as different.
    #
    #: (String | Addressable::URI uri) -> Addressable::URI
    def self.normalize_uri(uri)
      parsed_uri = Addressable::URI.parse(uri)

      normalized_path = parsed_uri.path.split(%r{(/)}).map do |segment|
        next segment if segment == "/"
        segment = Addressable::URI.unencode_component(segment)
        segment = Addressable::URI.encode_component(segment, Addressable::URI::CharacterClasses::PATH.gsub(%r{\\/}, ""))
        segment
      end.join

      # Ruby raises an error for a `%` followed by two characters that aren't hex digits, like `%zz`. Leave everything
      # else as it is, because changing the query string would break signed URLs.
      query = Addressable::URI.encode_component(parsed_uri.query, "[[:ascii:]&&[^ ]]")&.gsub(/%(?=\H\H)/, "%25")

      # Ruby is stricter about fragments, and raises an error for any `%` that isn't followed by two hex digits.
      fragment = Addressable::URI.encode_component(parsed_uri.fragment, "[[:ascii:]&&[^ ]]")&.gsub(/%(?!\h\h)/, "%25")

      Addressable::URI.new(
        scheme: parsed_uri.normalized_scheme,
        user: Addressable::URI.encode_component(parsed_uri.user, "[[:ascii:]&&[^ ]]"),
        password: Addressable::URI.encode_component(parsed_uri.password, "[[:ascii:]&&[^ ]]"),
        host: parsed_uri.normalized_host,
        port: parsed_uri.port,
        path: normalized_path.presence || "/",
        query: query,
        fragment: fragment,
      )
    end

    # @rbs error: Exception -- An exception raised while sending a request, one of the keys of {ERROR_STATUSES}.
    # @rbs return: Integer -- The status code of the fake response returned instead.
    def self.error_status(error)
      ERROR_STATUSES.find { |klass, _| error.is_a?(klass) }.last
    end

    def initialize #: void
      @middleware = { redirector: { max_redirects: MAX_REDIRECTS }, session: { cookie_jar: HTTP::CookieJar.new }}
      @headers = Faraday::Utils::Headers.new("Accept-Encoding" => "gzip")
      @cookies = {}
      @timeout = DEFAULT_TIMEOUT
      @max_size = DEFAULT_MAX_SIZE
      @proxy = nil
      @public_only = false
    end

    #: (String | Danbooru::URL url, **untyped options) -> Response
    def get(url, **options)
      request(:get, url, **options)
    end

    #: (String | Danbooru::URL url, **untyped options) -> Response
    def head(url, **options)
      request(:head, url, **options)
    end

    #: (String | Danbooru::URL url, **untyped options) -> Response
    def put(url, **options)
      request(:put, url, **options)
    end

    #: (String | Danbooru::URL url, **untyped options) -> Response
    def post(url, **options)
      request(:post, url, **options)
    end

    #: (String | Danbooru::URL url, **untyped options) -> Response
    def delete(url, **options)
      request(:delete, url, **options)
    end

    #: (String | Danbooru::URL url, **untyped options) -> Response
    def get!(url, **options)
      request!(:get, url, **options)
    end

    #: (String | Danbooru::URL url, **untyped options) -> Response
    def post!(url, **options)
      request!(:post, url, **options)
    end

    #: ((String | Danbooru::URL)? url, **untyped options) -> (Hash[String, untyped] | Array[untyped] | Nokogiri::HTML5::Document)?
    def parsed_get(url, **options)
      parsed_request(:get, url, **options)
    end

    #: ((String | Danbooru::URL)? url, **untyped options) -> (Hash[String, untyped] | Array[untyped] | Nokogiri::HTML5::Document)?
    def parsed_post(url, **options)
      parsed_request(:post, url, **options)
    end

    # @rbs max_redirects: Integer -- The maximum number of redirects to follow.
    # @rbs allow: (^(Addressable::URI, Addressable::URI) -> bool)? -- Called with the old and new URL of each
    #   redirect. Returns false to not follow it.
    # @rbs return: Danbooru::Http -- A new HTTP client that follows redirects.
    def follow(max_redirects: MAX_REDIRECTS, allow: nil)
      use(redirector: { max_redirects:, allow: })
    end

    def no_follow #: Danbooru::Http
      disable_middleware(:redirector)
    end

    # @rbs size: Integer -- The max size of response bodies, after decompression.
    # @rbs return: Danbooru::Http
    def max_size(size)
      dup.tap { it.max_size = size }
    end

    # @rbs seconds: Numeric -- The max time to wait for each request, including the time to download the response.
    # @rbs return: Danbooru::Http
    def timeout(seconds)
      dup.tap { it.timeout = seconds }
    end

    # @rbs value: String -- The value of the Authorization header.
    # @rbs return: Danbooru::Http
    def auth(value)
      headers(Authorization: value)
    end

    #: (user: String, pass: String) -> Danbooru::Http
    def basic_auth(user:, pass:)
      auth("Basic #{Base64.strict_encode64("#{user}:#{pass}")}")
    end

    # @rbs headers: Hash[String | Symbol, _ToS] -- The headers to add to every request.
    # @rbs return: Danbooru::Http
    def headers(headers)
      dup.tap { it.headers = merge_headers(headers) }
    end

    # @rbs cookies: Hash[String | Symbol, _ToS] -- The cookies to send with every request.
    # @rbs return: Danbooru::Http
    def cookies(cookies)
      dup.tap { it.cookies = @cookies.merge(cookies.to_h { |name, value| [name.to_s, value.to_s] }) }
    end

    # Enable middleware. Each one is given by name, or as a hash of names and options. Middleware given by name uses its
    # default options, so `use(:session)` starts a new session without the old one's cookies.
    #
    # @example
    #   Danbooru::Http.use(:spoof_referrer).use(retriable: { max_retries: 20 })
    #
    #: (*Symbol names, **Hash[Symbol, untyped] options) -> Danbooru::Http
    def use(*names, **options)
      defaults = names.index_with { |name| (name == :session) ? { cookie_jar: HTTP::CookieJar.new } : {} } #: Hash[Symbol, Hash[Symbol, untyped]]
      dup.tap { it.middleware = @middleware.merge(defaults).merge(options) }
    end

    #: (*Symbol names) -> Danbooru::Http
    def disable_middleware(*names)
      dup.tap { it.middleware = @middleware.except(*names) }
    end

    # @rbs expires_in: ActiveSupport::Duration | Integer -- How long to cache the response for, in seconds if an
    #   Integer.
    # @rbs key: (String | ^(Faraday::Env) -> String)? -- The cache key to use, or a Proc that's called with the request
    #   and returns it.
    # @rbs if: (^(Response) -> bool)? -- A condition to check before caching the response. If it returns false, the
    #   response won't be cached. By default, only 2xx and 3xx responses are cached, so errors like 403s and 429s aren't.
    # @rbs race_condition_ttl: (ActiveSupport::Duration | Integer)? -- How long to keep serving the expired response to
    #   other requests while one request refetches it.
    # @rbs return: Danbooru::Http -- A new HTTP client with caching enabled.
    def cache(expires_in, key: nil, if: nil, race_condition_ttl: nil)
      use(cache: { expires_in: expires_in, key: key, if: binding.local_variable_get(:if), race_condition_ttl: race_condition_ttl })
    end

    #: (?url: String?) -> Danbooru::Http
    def proxy(url: Danbooru.config.http_proxy)
      return self if url.blank?

      dup.tap { it.proxy = Danbooru::URL.parse!(url).to_s }
    end

    # allow requests only to public IPs, not to local or private networks.
    def public_only #: Danbooru::Http
      dup.tap { it.public_only = true }
    end

    # Return the URL that the given URL redirects to, or nil on error. This does not follow multiple redirects.
    #
    # @rbs url: String | Danbooru::URL -- The URL to request.
    # @rbs method: String -- The HTTP method to use, GET or HEAD. HEAD may be faster, but may fail for some sites.
    # @rbs **options: untyped -- The request options, like `params:` or `headers:`.
    # @rbs return: Danbooru::URL? -- The URL this URL redirects to, or nil on error.
    def redirect_url(url, method: "HEAD", **options)
      response = no_follow.request(method.downcase, url, **options)
      return nil unless response.status.redirect?
      Danbooru::URL.parse(response.headers["Location"].to_s)
    end

    concerning :DownloadMethods do
      # Download a file from `url` and return a {MediaFile}.
      #
      # @rbs url: String -- the URL to download
      # @rbs file: Danbooru::Tempfile -- the file to download the URL to
      # @rbs return: [Danbooru::Http::Response, MediaFile] -- the HTTP response and the downloaded file
      # @raise [DownloadError] if the server returns a non-200 OK response
      # @raise [FileTooLargeError] if the file exceeds Danbooru's maximum download size.
      def download_media(url, file: Danbooru::Tempfile.new("danbooru-download-#{url.parameterize.truncate(96)}-", binmode: true))
        response = request(:get, url, stream: true)
        raise DownloadError.new("#{url} failed with code #{response.status}", response: response) if response.status != 200

        response.each_chunk { file.write(it) }
        file.rewind
        [response, MediaFile.open(file)]
      rescue StandardError
        response&.close
        file.close
        raise
      end
    end

    protected

    attr_writer :middleware #: Hash[Symbol, Hash[Symbol, untyped]]
    attr_writer :headers #: Faraday::Utils::Headers
    attr_writer :cookies #: Hash[String, String]
    attr_writer :timeout #: Numeric
    attr_writer :max_size #: Integer
    attr_writer :proxy #: String?
    attr_writer :public_only #: bool

    # Perform a HTTP request for the given URL. On error, return a fake 5xx
    # response so the caller doesn't have to deal with exceptions, except for
    # errors while reading the body of a streamed response.
    #
    # @rbs method: Symbol | String -- the HTTP method
    # @rbs url: String | Danbooru::URL -- the URL to request
    # @rbs format: Symbol? -- if present, override the response's content type to be this format (:json or :html).
    # @rbs stream: bool -- if true, return the response before downloading its body. The body has to be read with
    #   {Response#each_chunk}, or closed with {Response#close}.
    # @rbs params: Hash[String | Symbol, untyped] -- the URL params to add to the URL
    # @rbs headers: Hash[String | Symbol, _ToS] -- the request headers
    # @rbs form: Hash[String | Symbol, untyped]? -- the form to send in the request body. It's sent as a multipart form if any
    #   value is a file (anything with a `read` method), or as a urlencoded form otherwise.
    # @rbs json: untyped -- the object to send as JSON in the request body
    # @rbs body: String? -- the request body
    # @rbs return: Danbooru::Http::Response -- the HTTP response
    def request(method, url, format: nil, stream: false, params: {}, headers: {}, form: nil, json: nil, body: nil) # rubocop:disable Metrics/ParameterLists
      uri = Addressable::URI.parse(url.to_s)
      uri.query = [uri.query.presence, URI.encode_www_form(params.to_a)].compact.join("&") if params.present?

      headers = merge_headers(headers)
      cookie = [headers["Cookie"], *@cookies.map { |name, value| "#{name}=#{value}" }].compact_blank.join("; ")
      headers["Cookie"] = cookie if cookie.present?

      if body.nil? && form.to_h.values.any? { it.respond_to?(:read) }
        # The gem doesn't escape names, so a quote or newline in one could add headers to the form.
        body = form&.to_h do |name, value|
          name = name.to_s.gsub(/["\r\n]/) { CGI.escape(it) }
          next [name, value] unless value.respond_to?(:read)

          value.rewind
          filename = File.basename(value.try(:path) || "file").gsub(/["\r\n]/) { CGI.escape(it) }
          [name, Faraday::Multipart::FilePart.new(value, "application/octet-stream", filename)]
        end
      elsif body.nil? && form
        body = Rack::Utils.build_nested_query(form)
        headers["Content-Type"] ||= "application/x-www-form-urlencoded"
      elsif body.nil? && json
        body = json.to_json
        headers["Content-Type"] ||= "application/json; charset=utf-8"
      end

      uri = Danbooru::Http.normalize_uri(uri)
      # Faraday treats URLs with other schemes or without a host as paths relative to the connection's URL.
      return Response.new(status: 599, uri: url.to_s) unless uri.scheme.in?(%w[http https]) && uri.host.present?

      response = connection.run_request(method.to_s.downcase.to_sym, uri.to_s, body, headers.to_h) do |req|
        req.options.context = { stream: }
      end

      response = Response.from_faraday(response)
      response.body unless stream # Read it now, so errors are returned as a fake response.
      response.uri.fragment ||= uri.fragment # Faraday drops the fragment, but browsers keep it, even after redirects.
      return response if format.nil?

      Response.new(status: response.code, headers: response.headers, body: response.body, uri: response.uri, mime_type: Mime::Type.lookup_by_extension(format).to_s)
    rescue *ERROR_STATUSES.keys => e
      Response.new(status: Danbooru::Http.error_status(e), uri: url.to_s)
    rescue Addressable::URI::InvalidURIError, URI::Error
      Response.new(status: 599, uri: "") # The response can't have the URL, because it can't be parsed.
    end

    # Perform a HTTP request for the given URL, raising an error on 4xx or 5xx
    # responses.
    #
    # @rbs method: Symbol -- the HTTP method
    # @rbs url: String | Danbooru::URL -- the URL to request
    # @rbs **options: untyped -- the request options (see {#request})
    # @rbs return: Danbooru::Http::Response -- the HTTP response
    # @raise [Danbooru::Http::Error] if the response was a 4xx or 5xx error
    def request!(method, url, **options)
      response = request(method, url, **options)

      if response.status.in?(200..399)
        response
      else
        raise Error.new("#{method.upcase} #{url} failed (HTTP #{response.status})", response: response)
      end
    end

    # Perform a HTTP request for the given URL and return the parsed JSON or HTML response.
    # Return nil on error, or if the URL was blank.
    #
    # @rbs method: Symbol -- The HTTP method.
    # @rbs url: (String | Danbooru::URL)? -- The URL to request.
    # @rbs **options: untyped -- The request options (see {#request}).
    # @rbs return: (Hash[String, untyped] | Array[untyped] | Nokogiri::HTML5::Document)? -- The parsed HTTP response
    #   body, or nil on error.
    def parsed_request(method, url, **options)
      return nil if url.blank?
      response = request(method, url, **options)
      return nil if response.code != 200
      response.parse
    rescue ParseError
      nil
    end

    private

    # Add the given headers to the default ones. Names given as symbols are capitalized, like `referer:` to `Referer`,
    # because some sites block requests with lowercase names. Names given as strings are sent as they are.
    #
    # @rbs headers: Hash[String | Symbol, _ToS]
    # @rbs return: Faraday::Utils::Headers
    def merge_headers(headers)
      @headers.merge(headers.to_h { |name, value| [name.is_a?(Symbol) ? name.to_s.split("-").map(&:capitalize).join("-") : name, value.to_s] })
    end

    def connection #: Faraday::Connection
      connection = Faraday.new(request: { timeout: @timeout, params_encoder: RawQueryEncoder }) do |faraday|
        # Before our own middleware, so the form is only encoded once, and the cache can tell that it's a file upload.
        faraday.request(:multipart)
        @middleware.each { |name, options| faraday.use(MIDDLEWARE.fetch(name), **options) }
        faraday.use(ResponseReader, max_size: @max_size)

        faraday.adapter(Adapter, public_only: @public_only)
      end

      # Set the proxy even when it's nil, so Faraday doesn't use the proxy from the `http_proxy` environment variable.
      connection.proxy = @proxy
      connection
    end
  end
end
