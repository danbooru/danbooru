# frozen_string_literal: true

# A HTTP response returned by {Danbooru::Http}. This doesn't depend on the underlying HTTP library, so callers aren't
# tied to a particular HTTP backend.
module Danbooru
  class Http
    class Response
      # A HTTP status code. Behaves like an Integer, with predicates for checking the status class.
      # @rbs skip
      class Status < DelegateClass(Integer)
        def code
          __getobj__
        end

        # The code and its reason phrase, like "404 Not Found", or just "591" for unknown codes.
        def to_s
          [code, Rack::Utils::HTTP_STATUS_CODES[code]].compact.join(" ")
        end

        def success?
          in?(200..299)
        end

        def redirect?
          in?(300..399)
        end

        def client_error?
          in?(400..499)
        end

        def server_error?
          in?(500..599)
        end
      end

      # The HTTP status code. Failed requests have a fake 59x status code (see {Danbooru::Http::ERROR_STATUSES}).
      attr_reader :status #: Status

      # The HTTP status code as a plain Integer.
      delegate :code, to: :status

      # The response headers. Header names are case-insensitive.
      attr_reader :headers #: Rack::Headers

      # The URI of the request. For redirected requests, this is the final URI.
      attr_reader :uri #: Addressable::URI

      # The MIME type of the response, without parameters (e.g. "text/html").
      attr_reader :mime_type #: String?

      # The response body. Empty for downloads that were read with `each_chunk`.
      def body #: String
        @body.to_s
      end

      # Download the body of a streamed response, and yield each piece as it arrives, or return an enumerator if no block
      # is given. The enumerator has to be read to the end, or the response closed with {#close}. Otherwise the connection
      # stays open.
      #
      #: () { (String piece) -> void } -> void
      #: () -> Enumerator[String, void]
      def each_chunk(&)
        return enum_for(:each_chunk) unless block_given?

        body = @body
        body.is_a?(Body) ? body.each_chunk(&) : yield(body)
      end

      # Close the connection without reading the body.
      def close #: void
        body = @body
        body.close if body.is_a?(Body)
      end

      alias_method :to_s, :body

      #: (Faraday::Response response) -> Response
      def self.from_faraday(response)
        new(status: response.status.to_i, headers: response.headers.to_h, body: response.body || "", uri: response.env.url.to_s)
      end

      # @rbs status: Integer -- The HTTP status code.
      # @rbs uri: String | Addressable::URI -- The URI of the request.
      # @rbs headers: Hash[String, String | Array[String]] -- The response headers. Repeated headers have an array of values.
      # @rbs body: String | Body -- The response body.
      # @rbs mime_type: String? -- The MIME type, if overriding the Content-Type header.
      # @rbs return: void
      def initialize(status:, uri:, headers: {}, body: "", mime_type: nil)
        @status = Status.new(status.to_i)
        @headers = Rack::Headers.new.merge!(headers)
        @body = body.is_a?(String) ? +body : body
        @uri = Addressable::URI.parse(uri.to_s)
        @mime_type = mime_type || @headers["content-type"].to_s.split(";").first&.strip&.downcase.presence
      end

      # Parse the response body as JSON or HTML, based on its MIME type, or as the given format. XML is only parsed
      # when the caller asks for it, because `Hash.from_xml` is too slow to use on responses from untrusted sites.
      #
      # @rbs format: Symbol? -- The format to parse the body as (:json, :html, or :xml), instead of its MIME type.
      # @rbs return: (Hash[String, untyped] | Array[untyped] | Nokogiri::HTML5::Document)? -- The parsed body, or nil
      #   for HTML that's nested too deeply or has too many attributes on one element.
      # @raise [Danbooru::Http::ParseError] If the response can't be parsed as this format.
      def parse(format = nil)
        type = format || mime_type

        case type
        in :json | "application/json" | "application/ld+json" | "application/vnd.api+json"
          Danbooru::JSON.parse(body) || {}
        in :html | "text/html"
          parse_html
        in :xml
          parse_xml
        else
          # Leave out the URL, because it may contain an API key.
          raise ParseError, "Can't parse #{type.inspect} response"
        end
      end

      # @rbs return: Array[HTTP::Cookie] -- The cookies set by the Set-Cookie headers. Cookies that aren't valid for
      #   this URI (for example, cookies for other domains) are ignored.
      def cookies
        Array(headers["set-cookie"]).flat_map { HTTP::Cookie.parse(it.to_s, uri.to_s) }
      end

      private

      def parse_xml #: Hash[String, untyped]
        hash = begin
          Hash.from_xml(body)
        # Hash.from_xml raises many kinds of errors on bad input, like Date::Error for an invalid `type="date"` value.
        rescue StandardError => e
          raise ParseError, "Can't parse XML response (#{e.class})"
        end

        raise ParseError, "Can't parse empty XML response" if hash.nil?

        hash.with_indifferent_access
      end

      def parse_html #: Nokogiri::HTML5::Document?
        # XXX technically should use the charset from the http headers.
        html = (body.encoding == Encoding::UTF_8) ? body : body.dup.force_encoding("utf-8")
        Nokogiri::HTML5.parse(html)
      rescue ArgumentError => e
        raise unless e.message.match?(/Document tree depth limit exceeded|Attributes per element limit exceeded/)

        nil
      end
    end
  end
end
