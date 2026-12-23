# frozen_string_literal: true

# Middleware that logs each request and response, including the headers.
module Danbooru
  class Http
    class Logger < Middleware
      attr_reader :logger #: ::Logger

      #: (Faraday::Middleware | Faraday::Adapter app, ?logger: ::Logger) -> void
      def initialize(app, logger: ::Logger.new($stderr))
        super(app)
        @logger = logger
      end

      #: (Faraday::Env env) -> void
      def on_request(env)
        logger.info do
          headers = env.request_headers.map { |name, value| "#{name}: #{value}" }.join("\n")
          "> #{env.method.to_s.upcase} #{env.url}\n#{headers}\n"
        end
      end

      #: (Faraday::Env env) -> void
      def on_complete(env)
        logger.info do
          headers = env.response_headers.map { |name, value| "#{name}: #{value}" }.join("\n")
          "< #{env.status} | #{env.url}\n#{headers}\n"
        end
      end
    end
  end
end
