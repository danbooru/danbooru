# frozen_string_literal: true

module Danbooru
  class Http
    class Cache < HTTP::Feature
      attr_reader :expires_in, :key, :cache_if, :race_condition_ttl

      # @rbs expires_in: ActiveSupport::Duration | Integer
      # @rbs key: (String | Proc)?
      # @rbs if: Proc?
      # @rbs race_condition_ttl: (ActiveSupport::Duration | Integer)?
      def initialize(expires_in:, key: nil, if: nil, race_condition_ttl: nil)
        super()
        @expires_in = expires_in
        @race_condition_ttl = race_condition_ttl
        @key = key
        @cache_if = binding.local_variable_get(:if)
      end

      def self.register
        HTTP::Options.register_feature :cache, self
      end

      def perform(request, &block)
        request_key = cache_key(request)
        return yield request if request_key.nil?

        cached = ::Cache.get(request_key, expires_in, race_condition_ttl: race_condition_ttl) do
          response = yield request

          return response if !cacheable?(response)

          body = response.to_s
          { status: response.code, version: response.version, headers: response.headers.to_h, body: body.b, encoding: body.encoding.name }
        end

        ::HTTP::Response.new(
          status: cached[:status],
          version: cached[:version],
          headers: cached[:headers],
          body: cached[:body].dup.force_encoding(cached[:encoding]),
          request: request,
        )
      end

      def cacheable?(response)
        if cache_if.present?
          cache_if.call(response)
        else
          response.status.success? || response.status.redirect?
        end
      end

      # @rbs return: String? -- The cache key, or nil if the request can't be cached because its body isn't a string or
      #   a urlencoded form, like a multipart file upload.
      def cache_key(request)
        body = request.body.source
        body = body.to_s if body.is_a?(HTTP::FormData::Urlencoded)

        if key.present? && key.is_a?(Proc)
          "http:#{key.call(request)}"
        elsif key.present?
          "http:#{key}"
        elsif body.nil? || body.is_a?(String)
          "http:#{::Cache.hash({ method: request.verb, url: request.uri.to_s, headers: request.headers.sort, body: body && ::Cache.hash(body) }.to_json)}"
        end
      end
    end
  end
end
