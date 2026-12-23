# frozen_string_literal: true

# Middleware that caches responses. By default, only 2xx and 3xx responses are cached, and requests that upload files or
# stream the response aren't cached.
module Danbooru
  class Http
    class Cache < Middleware
      attr_reader :expires_in #: ActiveSupport::Duration | Integer
      attr_reader :key #: (String | ^(Faraday::Env) -> String)?
      attr_reader :cache_if #: (^(Response) -> bool)?
      attr_reader :race_condition_ttl #: (ActiveSupport::Duration | Integer)?

      # @rbs app: Faraday::Middleware | Faraday::Adapter -- The next middleware, or the adapter.
      # @rbs expires_in: ActiveSupport::Duration | Integer -- How long to cache the response for.
      # @rbs key: (String | ^(Faraday::Env) -> String)? -- The cache key, or a Proc that returns it. By default, it's
      #   based on the whole request.
      # @rbs if: (^(Response) -> bool)? -- Returns true if the response should be cached.
      # @rbs race_condition_ttl: (ActiveSupport::Duration | Integer)? -- How long to keep serving the expired response
      #   to other requests while one request refetches it.
      # @rbs return: void
      def initialize(app, expires_in:, key: nil, if: nil, race_condition_ttl: nil)
        super(app)
        @expires_in = expires_in
        @race_condition_ttl = race_condition_ttl
        @key = key
        @cache_if = binding.local_variable_get(:if)
      end

      #: (Faraday::Env env) -> Faraday::Response
      def call(env)
        request_key = cache_key(env)
        return app.call(env) if request_key.nil?

        cached = ::Cache.get(request_key, expires_in, race_condition_ttl: race_condition_ttl) do
          response = app.call(env)

          return response if !cacheable?(response)

          body = response.body.to_s
          { status: response.status, headers: response.headers.to_h, body: body.b, encoding: body.encoding.name }
        end

        finish_response(env, status: cached[:status], headers: cached[:headers], body: cached[:body].dup.force_encoding(cached[:encoding]))
      end

      #: (Faraday::Response response) -> bool
      def cacheable?(response)
        if (condition = cache_if)
          condition.call(Response.from_faraday(response))
        else
          response.status.to_i.in?(200..399)
        end
      end

      # @rbs env: Faraday::Env -- The env of the request.
      # @rbs return: String? -- The cache key, or nil if the request can't be cached because it's a multipart file
      #   upload, or a streamed download.
      def cache_key(env)
        return nil if env.request.context.to_h[:stream] || env.request_headers["Content-Type"].to_s.start_with?("multipart/")

        case (key = self.key.presence)
        when Proc
          "http:#{key.call(env)}"
        when String
          "http:#{key}"
        else
          body = env.request_body.to_s.presence
          "http:#{::Cache.hash({ method: env.method, url: env.url.to_s, headers: env.request_headers.sort, body: body && ::Cache.hash(body) }.to_json)}"
        end
      end
    end
  end
end
