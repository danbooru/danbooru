# frozen_string_literal: true

# A HTTP::Feature that automatically follows HTTP redirects.
#
# @see https://developer.mozilla.org/en-US/docs/Web/HTTP/Redirections
module Danbooru
  class Http
    class Redirector < HTTP::Feature
      # The request headers that are kept when a redirect goes to a different origin.
      CROSS_ORIGIN_HEADERS = %w[host connection user-agent accept accept-encoding accept-language referer].freeze

      # Raised instead of following a cross-origin redirect that would send the request body to the other host.
      class CrossOriginRedirectError < HTTP::Error; end

      # Raised when the Location header isn't a valid URL.
      class InvalidRedirectError < HTTP::Error; end

      # Raised instead of following a redirect that the `allow` option doesn't allow.
      class ProhibitedRedirectError < HTTP::Error; end

      attr_reader :max_redirects, :allow

      # @rbs max_redirects: Integer -- The maximum number of redirects to follow.
      # @rbs allow: Proc? -- Called with the old and new URL of each redirect. Returns false to not follow it.
      def initialize(max_redirects: 5, allow: nil)
        super()
        @max_redirects = max_redirects
        @allow = allow
      end

      def self.register
        HTTP::Options.register_feature :redirector, self
      end

      def perform(request, &block)
        response = yield request

        redirects = max_redirects
        while response.status.redirect? && response.headers["Location"].present?
          raise HTTP::Redirector::TooManyRedirectsError if redirects <= 0

          request = build_redirect(request, response)
          response = yield request
          redirects -= 1
        end

        response
      end

      def build_redirect(request, response)
        location = response.headers["Location"].to_s
        uri = HTTP::URI.parse(location)

        verb = request.verb
        verb = :get if response.status.in?([301, 302, 303]) && !request.verb.in?([:get, :head])

        redirect = request.redirect(uri, verb)
        raise ProhibitedRedirectError, "Refusing to follow redirect to #{redirect.uri.host}" if allow && !allow.call(request.uri, redirect.uri)

        if redirect.uri.origin != request.uri.origin
          # Don't follow cross-origin redirects that preserve the request body (like 307/308), so credentials in a POST
          # body aren't sent to other hosts.
          raise CrossOriginRedirectError, "Refusing to follow cross-origin #{response.status.code} redirect with a request body" unless redirect.body.empty?

          # httprb only removes the Authorization and Cookie headers when redirecting to a different origin. Remove every
          # header that isn't known to be safe, so custom credential headers like X-Api-Key aren't sent to other hosts.
          (redirect.headers.keys.map(&:downcase) - CROSS_ORIGIN_HEADERS).each { |name| redirect.headers.delete(name) }
        end

        redirect
      rescue Addressable::URI::InvalidURIError => e
        raise InvalidRedirectError, e.message
      end
    end
  end
end
