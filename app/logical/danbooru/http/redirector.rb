# frozen_string_literal: true

# Middleware that automatically follows HTTP redirects.
#
# @see https://developer.mozilla.org/en-US/docs/Web/HTTP/Redirections
module Danbooru
  class Http
    class Redirector < Middleware
      # The request headers that are kept when a redirect goes to a different origin.
      CROSS_ORIGIN_HEADERS = %w[host connection user-agent accept accept-encoding accept-language referer].freeze

      class Error < StandardError; end

      # Raised when a request is redirected more than `max_redirects` times.
      class TooManyRedirectsError < Error; end

      # Raised instead of following a cross-origin redirect that would send the request body to the other host.
      class CrossOriginRedirectError < Error; end

      # Raised when the Location header isn't a valid URL.
      class InvalidRedirectError < Error; end

      # Raised instead of following a redirect that the `allow` option doesn't allow.
      class ProhibitedRedirectError < Error; end

      attr_reader :max_redirects #: Integer
      attr_reader :allow #: (^(Addressable::URI, Addressable::URI) -> bool)?

      # @rbs app: Faraday::Middleware | Faraday::Adapter -- The next middleware, or the adapter.
      # @rbs max_redirects: Integer -- The maximum number of redirects to follow.
      # @rbs allow: (^(Addressable::URI, Addressable::URI) -> bool)? -- Called with the old and new URL of
      #   each redirect. Returns false to not follow it.
      # @rbs return: void
      def initialize(app, max_redirects: 5, allow: nil)
        super(app)
        @max_redirects = max_redirects
        @allow = allow
      end

      #: (Faraday::Env env) -> Faraday::Response
      def call(env)
        response = app.call(env)

        redirects = max_redirects
        while response.status.to_i.in?(300..399) && response.headers["Location"].present?
          close_response(response)
          raise TooManyRedirectsError, "Too many redirects" if redirects <= 0

          env = redirect(env, response)
          response = app.call(env)
          redirects -= 1
        end

        response
      end

      private

      # @rbs env: Faraday::Env -- The env of the request that was redirected.
      # @rbs response: Faraday::Response -- The redirect response.
      # @rbs return: Faraday::Env -- The env of the request to the redirect's URL.
      def redirect(env, response)
        method = env.method
        method = :get if response.status.in?([301, 302, 303]) && !method.in?([:get, :head])

        headers = env.request_headers.reject { |name, _| name.casecmp?("host") || (method == :get && name.downcase.in?(%w[content-type content-length])) }
        body = env.request_body unless method == :get

        from = Addressable::URI.parse(env.url.to_s)
        begin
          to = Danbooru::Http.normalize_uri(from.join(response.headers["Location"].to_s))
          url = URI.parse(to.to_s) #: URI::HTTP
        rescue Addressable::URI::InvalidURIError, URI::Error => e
          raise InvalidRedirectError, e.message
        end
        raise InvalidRedirectError, "Redirect URL doesn't have a host" if to.host.blank?
        raise ProhibitedRedirectError, "Refusing to follow redirect to #{to.host}" if (allow = self.allow) && !allow.call(from, to)

        if to.origin != from.origin
          # Don't follow cross-origin redirects that preserve the request body (like 307/308), so credentials in a POST
          # body aren't sent to other hosts.
          raise CrossOriginRedirectError, "Refusing to follow cross-origin #{response.status} redirect with a request body" unless body.to_s.empty?

          # Remove every header that isn't known to be safe, so credentials like the Authorization and Cookie headers,
          # or custom ones like X-Api-Key, aren't sent to other hosts.
          headers = headers.select { |name, _| name.downcase.in?(CROSS_ORIGIN_HEADERS) }
        end

        new_request(env, method:, url:, request_headers: headers, request_body: body)
      end
    end
  end
end
