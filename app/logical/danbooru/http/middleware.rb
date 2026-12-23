# frozen_string_literal: true

# The base class for {Danbooru::Http}'s middleware, like the redirector and the cache, which are enabled with
# {Danbooru::Http#use}. They never see exceptions from sending a request, because {ResponseReader} turns them into fake
# 5xx responses, but reading the response body can raise them.
#
# Define `on_request` or `on_complete` to change or look at each request or response, or `call` to do more than that,
# like sending the request again.
module Danbooru
  class Http
    class Middleware < Faraday::Middleware
      private

      # Build the env of a new request, like the one in `env` but with the given changes, to retry or redirect it.
      #
      # @rbs env: Faraday::Env -- The env of the previous request.
      # @rbs method: Symbol -- The HTTP method, like `:get`.
      # @rbs url: URI::HTTP -- The URL to request.
      # @rbs request_headers: Hash[String, String] -- The request headers.
      # @rbs request_body: (String | Faraday::Multipart::CompositeReadIO)? -- The request body.
      # @rbs return: Faraday::Env
      def new_request(env, method: env.method, url: env.url, request_headers: env.request_headers, request_body: env.request_body)
        # http.rb only rewinds a file upload after sending all of it, not if the connection failed partway through.
        request_body.rewind if request_body.is_a?(Faraday::Multipart::CompositeReadIO)

        # Built from scratch, because `Env#merge` can't unset the previous response, and merges the request headers.
        Faraday::Env.new.tap do |new_env|
          new_env.method = method
          new_env.url = url
          new_env.request_body = request_body
          new_env.request_headers = Faraday::Utils::Headers.from(request_headers)
          new_env.request = env.request
          new_env.ssl = env.ssl
        end
      end

      # Close the connection of a response that won't be returned, unless its body was already read.
      #: (Faraday::Response response) -> void
      def close_response(response)
        body = response.body
        body.close if body.is_a?(Body)
      end

      # Finish the request with the given response, instead of one from the site.
      #
      # @rbs env: Faraday::Env -- The env of the request.
      # @rbs status: Integer -- The HTTP status code.
      # @rbs headers: Hash[String, String] -- The response headers.
      # @rbs body: String -- The response body.
      # @rbs return: Faraday::Response
      def finish_response(env, status:, headers: {}, body: +"")
        env.status = status
        env.reason_phrase = nil
        env.response_headers = Faraday::Utils::Headers.from(headers)
        env.response_body = body
        (env.response = Faraday::Response.new).finish(env)
      end
    end
  end
end
