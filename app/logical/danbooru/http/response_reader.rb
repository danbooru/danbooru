# frozen_string_literal: true

# The innermost middleware of {Danbooru::Http}. It makes the response body a {Body}, which is downloaded, decompressed,
# and checked against the max size when something reads it.
#
# Errors from sending the request are turned into fake 5xx responses (see {Danbooru::Http::ERROR_STATUSES}), so the
# middleware above it doesn't have to handle exceptions. Reading the body can still raise the same errors.
module Danbooru
  class Http
    class ResponseReader < Middleware
      attr_reader :max_size #: Integer

      # @rbs app: Faraday::Middleware | Faraday::Adapter -- The next middleware, or the adapter.
      # @rbs max_size: Integer -- The max size of the body, after decompression.
      # @rbs return: void
      def initialize(app, max_size:)
        super(app)
        @max_size = max_size
      end

      #: (Faraday::Env env) -> Faraday::Response
      def call(env)
        response = app.call(env)

        # Header values can have bytes that aren't valid UTF-8.
        env.response_headers = Faraday::Utils::Headers.from(response.headers.to_h.transform_values { it.to_s.dup.force_encoding("UTF-8").scrub })
        env.response_body = Body.new(response.body, headers: env.response_headers, max_size:, encoding: body_encoding(env.response_headers))
        response
      rescue *ERROR_STATUSES.keys => e
        finish_response(env, status: Danbooru::Http.error_status(e))
      end

      private

      # @rbs headers: Faraday::Utils::Headers -- The response headers.
      # @rbs return: Encoding -- The encoding given by the Content-Type header's charset, or binary if there isn't one.
      def body_encoding(headers)
        content_type = headers["Content-Type"].to_s
        charset = content_type[/;[[:space:]]*charset="?([^";[:space:]]+)/i, 1]

        # Ruby can't decode dummy encodings like UTF-7 or UTF-16, so treat them like unknown ones.
        encoding = Encoding.find(charset) if charset.present?
        encoding = nil if encoding&.dummy?

        # JSON is UTF-8 by default (RFC 8259).
        encoding || (Encoding::UTF_8 if content_type.split(";").first.to_s.strip.casecmp?("application/json")) || Encoding::BINARY
      rescue ArgumentError
        Encoding::BINARY
      end
    end
  end
end
