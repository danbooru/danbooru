# frozen_string_literal: true

# Middleware that sends the URL itself as the Referer, unless the request already has one.
module Danbooru
  class Http
    class SpoofReferrer < Middleware
      #: (Faraday::Env env) -> void
      def on_request(env)
        env.request_headers["Referer"] = env.url.to_s if env.request_headers["Referer"].blank?
      end
    end
  end
end
