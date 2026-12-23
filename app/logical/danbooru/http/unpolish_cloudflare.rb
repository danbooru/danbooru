# frozen_string_literal: true

# Detect sites using Cloudflare Polish and bypass it by adding a random
# cache-busting URL param.
#
# @see https://support.cloudflare.com/hc/en-us/articles/360000607372-Using-Cloudflare-Polish-to-compress-images
module Danbooru
  class Http
    class UnpolishCloudflare < Middleware
      #: (Faraday::Env env) -> Faraday::Response
      def call(env)
        response = app.call(env)
        return response if response.headers["CF-Polished"].blank?

        close_response(response)
        url = env.url.dup
        url.query = [url.query.presence, "danbooru_no_polish=#{SecureRandom.uuid}"].compact.join("&")
        app.call(new_request(env, url:))
      end
    end
  end
end
