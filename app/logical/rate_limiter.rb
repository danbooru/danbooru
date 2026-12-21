# frozen_string_literal: true

# A RateLimiter handles HTTP rate limits for controller actions. Rate limits are
# based on the user, the user's IP, and the controller action.
#
# A RateLimiter is backed by RateLimit objects stored in the database, which
# track the rate limits with a token bucket algorithm. A RateLimiter object
# usually has two RateLimits, one for the current user and one for their IP.
#
# @see RateLimit
# @see ApplicationController#check_rate_limit
# @see https://en.wikipedia.org/wiki/Token_bucket
class RateLimiter
  class RateLimitError < StandardError; end

  attr_reader :action, :keys, :cost, :rate, :burst, :minimum_points, :enabled
  alias_method :enabled?, :enabled

  # @rbs action: String
  # @rbs keys: Array[String]
  # @rbs cost: Integer
  # @rbs rate: Numeric
  # @rbs burst: Integer
  # @rbs minimum_points: Integer
  # @rbs enabled: bool
  # @rbs return: void
  def initialize(action, keys = ["*"], cost: 1, rate: 1, burst: 1, minimum_points: -30, enabled: Danbooru.config.rate_limits_enabled?.to_s.truthy?)
    @action = action
    @keys = keys
    @cost = cost
    @rate = rate
    @burst = burst
    @minimum_points = minimum_points
    @enabled = enabled
  end

  # Create a RateLimiter object for the given action. A RateLimiter usually has
  # two RateLimits, one for the user and one for their IP. The action is
  # limited if either the user or their IP are limited.
  #
  # @rbs action: String -- An identifier for the action being rate limited.
  # @rbs user: User -- The current user.
  # @rbs request: ActionDispatch::Request? -- The HTTP request.
  # @rbs **options: untyped -- The `rate:` limit, in actions per second, and the `burst:` limit (the maximum number of
  #   actions you can perform in one burst before being rate limited).
  # @rbs return: RateLimiter -- The rate limit for the action.
  def self.build(action:, user:, request: nil, **options)
    remote_ip = request&.remote_ip
    ip_addr = Danbooru::IpAddress.parse(remote_ip) if remote_ip.present?

    keys = [] #: Array[String]
    keys << user.cache_key unless user.is_anonymous?
    keys << "ip/#{ip_addr.subnet.to_s}" if ip_addr.present?
    keys << "session/#{request.session.id}" if request.present? && request.cookie_jar.signed_or_encrypted[Danbooru.config.session_cookie_name].present? && request.session.present?

    RateLimiter.new(action, keys, **options)
  end

  def self.limited?(...)
    build(...).limited?
  end

  # @raise [RateLimitError] if the action is limited
  def limit!
    raise RateLimitError if limited?
  end

  # True if the action is limited for the user or their IP.
  def limited? #: bool
    enabled? && rate_limits.any?(&:limited?)
  end

  def as_json(options = {})
    hash = rate_limits.to_h { |limit| [limit.key, limit.points] }
    super(options).except("keys", "rate_limits").merge(limits: hash)
  end

  # Update or create the rate limits associated with this action.
  def rate_limits
    @rate_limits ||= RateLimit.create_or_update!(action: action, keys: keys, cost: cost, rate: rate, burst: burst, minimum_points: minimum_points)
  end
end
