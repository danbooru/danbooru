# frozen_string_literal: true

# Middleware that saves the cookies set by responses in a cookie jar, and sends them with later requests.
module Danbooru
  class Http
    class Session < Middleware
      attr_reader :cookie_jar #: HTTP::CookieJar

      # @rbs app: Faraday::Middleware | Faraday::Adapter -- The next middleware, or the adapter.
      # @rbs cookie_jar: HTTP::CookieJar -- The cookie jar. It's kept by the client, so it lasts between requests.
      # @rbs return: void
      def initialize(app, cookie_jar:)
        super(app)
        @cookie_jar = cookie_jar
      end

      #: (Faraday::Env env) -> void
      def on_request(env)
        saved_cookies = cookie_jar.each(env.url.to_s).to_h { |c| [c.name, c.value] }
        request_cookies = HTTP::Cookie.cookie_value_to_hash(env.request_headers["Cookie"].to_s)
        cookies = saved_cookies.merge(request_cookies).map { |name, value| "#{name}=#{value}" }.join("; ")
        env.request_headers["Cookie"] = cookies if cookies.present?
      end

      #: (Faraday::Env env) -> void
      def on_complete(env)
        Response.from_faraday(env.response).cookies.each { cookie_jar.add(it) }
      end
    end
  end
end
