# frozen_string_literal: true

# Middleware that automatically retries requests that return a 429 error
# or a Retry-After header, or that time out or fail to connect.
#
# @example
#   Danbooru::Http.use(:retriable).get(url)
#
# @see https://developer.mozilla.org/en-US/docs/Web/HTTP/Status/429
# @see https://developer.mozilla.org/en-US/docs/Web/HTTP/Headers/Retry-After
module Danbooru
  class Http
    class Retriable < Middleware
      attr_reader :max_retries #: Integer
      attr_reader :max_delay #: ActiveSupport::Duration

      # @rbs app: Faraday::Middleware | Faraday::Adapter -- The next middleware, or the adapter.
      # @rbs max_retries: Integer -- How many times to retry the request.
      # @rbs max_delay: ActiveSupport::Duration -- Don't retry if the site asks us to wait longer than this.
      # @rbs return: void
      def initialize(app, max_retries: 2, max_delay: 5.seconds)
        super(app)
        @max_retries = max_retries
        @max_delay = max_delay
      end

      #: (Faraday::Env env) -> Faraday::Response
      def call(env)
        response = send_request(env)

        retries = max_retries
        while retriable?(response) && retries > 0 && retry_delay(response) <= max_delay
          # Omit the query string and userinfo because they may contain API keys or other credentials.
          DanbooruLogger.info "Retrying url=#{Addressable::URI.parse(env.url.to_s).omit(:user, :password, :query, :fragment)} status=#{response.status} retries=#{retries} delay=#{retry_delay(response)}"

          retries -= 1
          sleep(retry_delay(response))
          close_response(response)
          response = send_request(new_request(env))
        end

        response
      end

      # Send the request, and read the body of a successful response, so the request is retried if that fails. Downloads
      # aren't read, because they're too large to keep in memory.
      #
      #: (Faraday::Env env) -> Faraday::Response
      def send_request(env)
        response = app.call(env)
        response.body.to_s if response.status.in?(200..299) && !env.request.context.to_h[:stream]
        response
      rescue *ERROR_STATUSES.keys => e
        finish_response(env, status: Danbooru::Http.error_status(e))
      end

      #: (Faraday::Response response) -> bool
      def retriable?(response)
        # 597 and 598 are fake errors returned when the request times out or the connection fails.
        response.status.in?([429, 597, 598])
      end

      # @rbs response: Faraday::Response -- The response to the failed request.
      # @rbs current_time: ActiveSupport::TimeWithZone -- The time to measure a Retry-After date from.
      # @rbs return: ActiveSupport::Duration -- How long to wait before retrying.
      def retry_delay(response, current_time: Time.zone.now)
        retry_after = response.headers["Retry-After"]

        if retry_after.blank? && response.status == 429
          max_delay
        elsif retry_after.blank?
          0.seconds
        elsif retry_after =~ /\A\d+\z/
          retry_after.to_i.seconds
        else
          retry_at = begin
            Time.zone.parse(retry_after)
          rescue ArgumentError # Raised for dates that are out of range, like `Mon, 99 Jan 2026`.
            nil
          end
          return 0.seconds if retry_at.blank?

          [retry_at - current_time, 0].max.seconds
        end
      end
    end
  end
end
