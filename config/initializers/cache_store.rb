Rails.application.configure do
  if Danbooru.config.redis_url.blank? || Rails.env.test?
    cache_config = [:memory_store, { size: 32.megabytes }]
  else
    cache_config = [
      :redis_cache_store,
      {
        url: Danbooru.config.redis_url,
        namespace: nil,
        connect_timeout: 1, # default: 1 second
        write_timeout: 0.5, # default: 1 second
        read_timeout: 0.5, # default: 1 second
        reconnect_attempts: 0, # default: 0
        # After 3 connection errors within 5 seconds, skip the cache for 5 seconds, then close the breaker after one successful connection or call.
        # This is one object instead of a hash so that all connections in the pool share it.
        circuit_breaker: RedisClient::CircuitBreaker.new(error_threshold: 3, error_timeout: 5, success_threshold: 1),
        error_handler: lambda { |method:, returning:, exception:|
          DanbooruLogger.log(exception, method: method, returning: returning)
        },
      },
    ]
  end

  cache_store = ActiveSupport::Cache.lookup_store(cache_config)

  config.cache_store = cache_store
  config.action_controller.cache_store = cache_store
  Rails.cache = cache_store
end
