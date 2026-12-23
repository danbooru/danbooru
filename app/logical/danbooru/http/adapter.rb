# frozen_string_literal: true

# Faraday's http.rb adapter, with an option to only connect to public IPs. With `public_only`, connections go through
# {ValidatingSocket}, which checks the IP the hostname resolves to and connects to that IP, so the hostname can't be
# made to resolve to a local IP when connecting (DNS rebinding).
module Danbooru
  class Http
    class Adapter < Faraday::Adapter::HTTP
      # @rbs app: (Faraday::Middleware | Faraday::Adapter)? -- Not used, because the adapter is always last.
      # @rbs public_only: bool -- If true, only allow connections to public IPs.
      # @rbs return: void
      def initialize(app = nil, public_only: false)
        super(app)
        @public_only = public_only
      end

      # Reads the body of a http.rb response, as it was sent by the server. This is all that {Body} needs from a backend.
      class Source
        # Turn http.rb's errors into Faraday's.
        #: [T] () { () -> T } -> T
        def self.convert_errors
          yield
        rescue ::HTTP::TimeoutError => e
          raise Faraday::TimeoutError, e
        rescue ::HTTP::ConnectionError => e
          raise Faraday::ConnectionFailed, e
        rescue OpenSSL::SSL::SSLError => e
          raise Faraday::SSLError, e
        end

        #: (HTTP::Response response) -> void
        def initialize(response)
          @response = response
        end

        # @rbs return: String? -- The next chunk of the body, or nil at the end.
        def read
          self.class.convert_errors { @response.body.readpartial }
        rescue EOFError
          nil
        end

        def close #: void
          @response.connection&.close
        end
      end

      private

      #: (Faraday::Env env) -> (HTTP::Session | HTTP::Client)
      def setup_connection(env)
        # The URL was already normalized by {Danbooru::Http.normalize_uri}. http.rb's own normalizer would also remove
        # `.` and `..` segments from the path, which changes the URL.
        client = super.use(normalize_uri: { normalizer: ::HTTP::URI.method(:parse) })
        client.default_options = client.default_options.with_socket_class(ValidatingSocket) if @public_only
        client
      end

      # Return the response as soon as the headers arrive, instead of after downloading the body, so middleware can skip
      # bodies it doesn't need, like the body of a redirect.
      #
      #: (Faraday::Env env) -> void
      def perform_request(env)
        method = env.method #: HTTP::verb
        response = Source.convert_errors do
          setup_connection(env).request(method, env.url.to_s, body: env.body, ssl_context: ssl_context(env.ssl))
        end

        # Pass the headers as a hash, so repeated headers like Set-Cookie are joined, like the Net::HTTP adapter does.
        # Otherwise Faraday copies them one at a time, and keeps only the last one.
        save_response(env, response.code, Source.new(response), response.headers.to_h, response.status.reason)
      end
    end
  end
end
