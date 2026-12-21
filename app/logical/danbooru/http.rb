# frozen_string_literal: true

# The HTTP client used by Danbooru for all outgoing HTTP requests. A wrapper
# around the http.rb gem that adds some helper methods and custom behavior:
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
# @example
#   http = Danbooru::Http.new
#   response = http.get("https://danbooru.donmai.us/posts.json")
#   json = response.parse
#
module Danbooru
  class Http
    class Error < StandardError
      attr_reader :response

      def initialize(message = nil, response: nil)
        super(message)
        @response = response
      end
    end

    class DownloadError < Error; end
    class FileTooLargeError < Error; end
    class DecompressionError < Error; end
    class ParseError < StandardError; end

    Danbooru::Http::Cache.register
    Danbooru::Http::Logger.register
    Danbooru::Http::MaxSize.register
    Danbooru::Http::Redirector.register
    Danbooru::Http::Retriable.register
    Danbooru::Http::Session.register
    Danbooru::Http::SpoofReferrer.register
    Danbooru::Http::UnpolishCloudflare.register

    DEFAULT_USER_AGENT = "Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:108.0) Gecko/20100101 Firefox/108.0"

    DEFAULT_MAX_SIZE = 10.megabytes # The max size of response bodies, after decompression. Media downloads use a larger limit.
    DEFAULT_TIMEOUT = 20
    MAX_REDIRECTS = 5

    # The fake status codes returned when a request raises an exception. Ordered from most to least specific.
    ERROR_STATUSES = {
      OpenSSL::SSL::SSLError => 590,
      ValidatingSocket::ProhibitedIpError => 591,
      FileTooLargeError => 595,
      DecompressionError => 599,
      HTTP::Redirector::TooManyRedirectsError => 596,
      Danbooru::Http::Redirector::CrossOriginRedirectError => 596,
      Danbooru::Http::Redirector::InvalidRedirectError => 596,
      Danbooru::Http::Redirector::ProhibitedRedirectError => 596,
      HTTP::TimeoutError => 597,
      HTTP::ConnectionError => 598,
      Resolv::ResolvError => 598,
      HTTP::Error => 599,
    }.freeze

    attr_accessor :http

    class << self
      delegate :get, :head, :put, :post, :delete, :parsed_get, :parsed_post, :redirect_url, :cache, :follow, :max_size, :timeout, :auth, :basic_auth, :headers, :cookies, :use, :proxy, :public_only, :download_media, to: :new
    end

    # The default HTTP client.
    def self.default
      Danbooru::Http::ApplicationClient.new
        .timeout(DEFAULT_TIMEOUT)
        .headers("Accept-Encoding": "gzip")
        .use(normalize_uri: { normalizer: method(:normalize_uri) })
        .use(max_size: { max_size: DEFAULT_MAX_SIZE })
        .use(redirector: { max_redirects: MAX_REDIRECTS })
        .use(:session)
    end

    # The default HTTP client for requests to external websites. This includes API calls to external services, fetching source data, and downloading images.
    def self.external
      if Danbooru.config.http_proxy.present?
        # XXX The `proxy` option is incompatible with the `public_only` option. When using a proxy, the proxy itself
        # should be configured to block HTTP requests to IPs on the local network.
        new.proxy.headers("User-Agent": DEFAULT_USER_AGENT)
      else
        new.public_only.headers("User-Agent": DEFAULT_USER_AGENT)
      end
    end

    # The default HTTP client for API calls to internal services controlled by Danbooru.
    def self.internal
      new.headers("User-Agent": "#{Danbooru.config.canonical_app_name}/#{Rails.application.config.x.git_hash}")
    end

    # Normalizes the URI before performing a request. Percent-encodes special characters to avoid "URI must be ascii only"
    # and "bad URI(is not URI?)" errors.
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

      HTTP::URI.new(
        scheme: parsed_uri.scheme,
        user: parsed_uri.user,
        password: parsed_uri.password,
        host: parsed_uri.host,
        port: parsed_uri.port,
        path: normalized_path,
        query: query,
        fragment: fragment,
      )
    end

    def initialize
      @http = Danbooru::Http.default
    end

    def initialize_dup(old)
      @http = old.http.dup
    end

    def get(url, **options)
      request(:get, url, **options)
    end

    def head(url, **options)
      request(:head, url, **options)
    end

    def put(url, **options)
      request(:put, url, **options)
    end

    def post(url, **options)
      request(:post, url, **options)
    end

    def delete(url, **options)
      request(:delete, url, **options)
    end

    def get!(url, **options)
      request!(:get, url, **options)
    end

    def post!(url, **options)
      request!(:post, url, **options)
    end

    def parsed_get(url, **options)
      parsed_request(:get, url, **options)
    end

    def parsed_post(url, **options)
      parsed_request(:post, url, **options)
    end

    # @rbs max_redirects: Integer -- The maximum number of redirects to follow.
    # @rbs allow: Proc? -- Called with the old and new URL of each redirect. Returns false to not follow it.
    # @rbs return: Danbooru::Http -- A new HTTP client that follows redirects.
    def follow(max_redirects: MAX_REDIRECTS, allow: nil)
      use(redirector: { max_redirects:, allow: })
    end

    def no_follow
      disable_feature(:redirector)
    end

    def max_size(size)
      use(max_size: { max_size: size })
    end

    def timeout(*args)
      dup.tap { |o| o.http = o.http.timeout(*args) }
    end

    def auth(*args)
      dup.tap { |o| o.http = o.http.auth(*args) }
    end

    def basic_auth(*args)
      dup.tap { |o| o.http = o.http.basic_auth(*args) }
    end

    def headers(*args)
      dup.tap { |o| o.http = o.http.headers(*args) }
    end

    def cookies(*args)
      dup.tap { |o| o.http = o.http.cookies(*args) }
    end

    def use(*args)
      dup.tap { |o| o.http = o.http.use(*args) }
    end

    def disable_feature(*features)
      dup.tap do |o|
        options = o.http.default_options.dup
        options.features = options.features.without(*features)
        o.http = o.http.branch(options)
      end
    end

    # @rbs expires_in: ActiveSupport::Duration | Integer -- How long to cache the response for, in seconds if an
    #   Integer.
    # @rbs key: (String | Proc)? -- The cache key to use. If a Proc, it will be called with the request as an argument.
    # @rbs if: Proc? -- A condition to check before caching the response. If it returns false, the response won't be
    #   cached. By default, only 2xx and 3xx responses are cached, so errors like 403s and 429s aren't.
    # @rbs race_condition_ttl: (ActiveSupport::Duration | Integer)? -- How long to keep serving the expired response to
    #   other requests while one request refetches it.
    # @rbs return: Danbooru::Http -- A new HTTP client with caching enabled.
    def cache(expires_in, key: nil, if: nil, race_condition_ttl: nil)
      use(cache: { expires_in: expires_in, key: key, if: binding.local_variable_get(:if), race_condition_ttl: race_condition_ttl })
    end

    def proxy(url: Danbooru.config.http_proxy)
      return self if url.blank?
      parsed_url = Danbooru::URL.parse!(url)

      dup.tap do |o|
        o.http = o.http.via(parsed_url.host, parsed_url.port, parsed_url.http_user, parsed_url.password)
      end
    end

    # allow requests only to public IPs, not to local or private networks.
    def public_only
      dup.tap do |o|
        o.http = o.http.dup.tap do |http|
          http.default_options = http.default_options.with_socket_class(ValidatingSocket)
        end
      end
    end

    # Return the URL that the given URL redirects to, or nil on error. This does not follow multiple redirects.
    #
    # @rbs method: String -- The HTTP method to use, GET or HEAD. HEAD may be faster, but may fail for some sites.
    # @rbs **options: untyped -- The request options, like `params:` or `headers:`.
    # @rbs return: Danbooru::URL? -- The URL this URL redirects to, or nil on error.
    def redirect_url(url, method: "HEAD", **options)
      response = no_follow.request(method.downcase, url, **options)
      return nil unless response.status.redirect?
      Danbooru::URL.parse(response.headers["Location"])
    end

    # Convert an exception raised by a request into a fake 5xx response. Used by the HTTP features in {ApplicationClient}.
    #
    # @rbs error: Exception -- the exception, one of the keys of {ERROR_STATUSES}
    # @rbs return: HTTP::Response -- a fake response with an empty body
    def self.error_response(error, method, url)
      status = ERROR_STATUSES.find { |klass, _| error.is_a?(klass) }.last
      ::HTTP::Response.new(status: status, version: "1.1", body: "", request: ::HTTP::Request.new(verb: method, uri: url))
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
        response = request(:get, url, buffer: false)
        raise DownloadError.new("#{url} failed with code #{response.status}", response: response) if response.status != 200

        response.each_chunk { |chunk| file.write(chunk) }

        file.rewind
        [response, MediaFile.open(file)]
      rescue StandardError
        file.close
        raise
      end
    end

    protected

    # Perform a HTTP request for the given URL. On error, return a fake 5xx
    # response so the caller doesn't have to deal with exceptions.
    #
    # @rbs method: Symbol | String -- the HTTP method
    # @rbs url: String -- the URL to request
    # @rbs format: Symbol? -- if present, override the response's content type to be this format (:json or :html).
    # @rbs buffer: bool -- if true, read the full response body upfront so that errors while reading it
    #   (including the body being too large) occur now instead of later. If false, the body can be streamed.
    # @rbs params: Hash[untyped, untyped] -- the URL params to add to the URL
    # @rbs headers: Hash[untyped, untyped] -- the request headers
    # @rbs form: Hash[untyped, untyped]? -- the form to send in the request body. It's sent as a multipart form if any
    #   value is a file (anything with a `read` method), or as a urlencoded form otherwise.
    # @rbs json: untyped -- the object to send as JSON in the request body
    # @rbs body: String? -- the request body
    # @rbs return: Danbooru::Http::Response -- the HTTP response
    def request(method, url, format: nil, buffer: true, params: {}, headers: {}, form: nil, json: nil, body: nil) # rubocop:disable Metrics/ParameterLists
      url = url.to_s
      uri = Addressable::URI.parse(url)
      uri.query = [uri.query.presence, URI.encode_www_form(params.to_a)].compact.join("&") if params.present?
      headers = headers.to_h { |name, value| [name.to_s, value.to_s] }

      if body.nil? && form.to_h.values.any? { it.respond_to?(:read) }
        multipart_form = form&.to_h do |name, value|
          name = name.to_s.gsub(/["\r\n]/) { CGI.escape(it) }
          next [name, value] unless value.respond_to?(:read)

          value.rewind
          filename = File.basename(value.try(:path) || "file").gsub(/["\r\n]/) { CGI.escape(it) }
          [name, HTTP::FormData::File.new(value, filename: filename)]
        end
      elsif body.nil? && form
        body = Rack::Utils.build_nested_query(form)
        headers["Content-Type"] ||= "application/x-www-form-urlencoded"
      elsif body.nil? && json
        body = json.to_json
        headers["Content-Type"] ||= "application/json; charset=utf-8"
      end

      response = http.send(method, uri.to_s, headers:, body:, form: multipart_form)

      Response.new(
        status: response.code,
        headers: response.headers.to_h,
        body: buffer ? response.to_s : response.body,
        uri: response.uri,
        mime_type: (Mime::Type.lookup_by_extension(format).to_s if format),
      )
    rescue *ERROR_STATUSES.keys => e
      Response.new(status: ERROR_STATUSES.find { |klass, _| e.is_a?(klass) }.last, uri: url)
    end

    # Perform a HTTP request for the given URL, raising an error on 4xx or 5xx
    # responses.
    #
    # @rbs method: Symbol -- the HTTP method
    # @rbs url: String -- the URL to request
    # @rbs **options: untyped -- the URL parameters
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
    # @rbs url: String -- The URL to request.
    # @rbs **options: untyped -- The URL parameters.
    # @rbs return: (Hash[untyped, untyped] | Array[untyped] | Nokogiri::HTML::Document)? -- The parsed HTTP response
    #   body, or nil on error.
    def parsed_request(method, url, **options)
      return nil if url.blank?
      response = request(method, url, **options)
      return nil if response.code != 200
      response.parse
    rescue ParseError
      nil
    end
  end
end
