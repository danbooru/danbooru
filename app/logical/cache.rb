# frozen_string_literal: true

# A wrapper around `Rails.cache` that adds some extra helper methods. All
# Danbooru code should use this class instead of using `Rails.cache` directly.
#
# In production, the cache is backed by Redis. In development, it's a temporary
# in-memory cache.
#
# @see config/initializers/cache_store.rb
# @see https://guides.rubyonrails.org/caching_with_rails.html#cache-stores
# @see https://api.rubyonrails.org/classes/ActiveSupport/Cache/RedisCacheStore.html
class Cache
  # Get multiple values from the cache at once. The block is called once with all the keys that aren't cached, so they
  # can be generated in one batch.
  # @rbs keys: Array[String] -- the list of keys to fetch
  # @rbs prefix: String -- a prefix for each cache key
  # @rbs expiry_in_seconds: ActiveSupport::Duration | Integer -- the lifetime of the cached values
  # @rbs return: Hash[String, untyped] -- a map from cache keys to cache values
  # @rbs &: (Array[String] missing_keys) -> Hash[String, untyped] -- Given the keys that weren't in the cache, returns
  #   a map from each missing key to its value.
  def self.get_multi(keys, prefix, expiry_in_seconds)
    raise ArgumentError, "Cache entries must have an expiry" if expiry_in_seconds.nil?

    cache_key = ->(key) { "#{prefix}:#{Cache.hash(key)}" }
    sanitized_key_to_key_hash = keys.index_by(&cache_key)

    cached = Rails.cache.read_multi(*sanitized_key_to_key_hash.keys).transform_keys(&sanitized_key_to_key_hash)
    missing_keys = keys.uniq - cached.keys
    return cached if missing_keys.empty?

    generated = yield missing_keys
    Rails.cache.write_multi(generated.transform_keys(&cache_key), expires_in: expiry_in_seconds)
    cached.merge(generated)
  end

  # Get a value from the cache, without writing anything.
  # @rbs key: String -- the key to read
  # @rbs return: untyped -- the cached value, or nil if it isn't cached
  def self.read(key)
    Rails.cache.read(key)
  end

  # Get a value from the cache. If the value isn't in the cache, use the block
  # to generate the value and cache it.
  # @rbs key: String -- the key to fetch
  # @rbs expiry_in_seconds: ActiveSupport::Duration | Integer -- the lifetime of the cached value
  # @rbs **options: untyped -- options to pass to Rails.cache.fetch
  # @rbs &block: () -> untyped -- generates the value if it isn't cached
  # @rbs return: untyped -- the cached value
  def self.get(key, expiry_in_seconds, **options, &block)
    raise ArgumentError, "Cache.get needs a block; use Cache.read to read without writing" if block.nil?
    raise ArgumentError, "Cache entries must have an expiry" if expiry_in_seconds.nil?

    Rails.cache.fetch(key, expires_in: expiry_in_seconds, **options, &block)
  end

  # Write a value to the cache.
  # @rbs key: String -- the key to cache
  # @rbs value: untyped -- the value to cache
  # @rbs expiry_in_seconds: ActiveSupport::Duration | Integer -- the lifetime of the cached value
  # @rbs return: untyped -- the cached value
  def self.put(key, value, expiry_in_seconds)
    raise ArgumentError, "Cache entries must have an expiry" if expiry_in_seconds.nil?

    Rails.cache.write(key, value, expires_in: expiry_in_seconds)
    value
  end

  # Remove a value from the cache.
  # @rbs key: String -- the key to remove
  def self.delete(key)
    Rails.cache.delete(key)
    nil
  end

  # Clear the entire cache.
  def self.clear
    Rails.cache.clear
  end

  # Hash a cache key.
  # @rbs string: String -- the cache key to hash
  # @rbs return: String -- the hashed key
  def self.hash(string)
    Digest::SHA256.base64digest(string)
  end
end
