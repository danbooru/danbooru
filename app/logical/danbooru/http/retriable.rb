# frozen_string_literal: true

# A HTTP::Feature that automatically retries requests that return a 429 error
# or a Retry-After header, or that time out or fail to connect.
#
# @example
#   Danbooru::Http.use(:retriable).get(url)
#
# @see https://developer.mozilla.org/en-US/docs/Web/HTTP/Status/429
# @see https://developer.mozilla.org/en-US/docs/Web/HTTP/Headers/Retry-After
module Danbooru
  class Http
    class Retriable < HTTP::Feature
      attr_reader :max_retries, :max_delay

      def initialize(max_retries: 2, max_delay: 5.seconds)
        super()
        @max_retries = max_retries
        @max_delay = max_delay
      end

      def self.register
        HTTP::Options.register_feature :retriable, self
      end

      def perform(request, &block)
        response = yield request

        retries = max_retries
        while retriable?(response) && retries > 0 && retry_delay(response) <= max_delay
          # Omit the query string and userinfo because they may contain API keys or other credentials.
          DanbooruLogger.info "Retrying url=#{request.uri.omit(:user, :password, :query, :fragment)} status=#{response.status} retries=#{retries} delay=#{retry_delay(response)}"

          retries -= 1
          sleep(retry_delay(response))
          response = yield request
        end

        response
      end

      def retriable?(response)
        # 597 and 598 are fake errors returned when the request times out or the connection fails.
        response.status.in?([429, 597, 598])
      end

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
