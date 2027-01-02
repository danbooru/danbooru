# frozen_string_literal: true

class RateLimit < ApplicationRecord
  attribute :id, :id, limit: 8

  # This must be longer than the slowest rate limit takes to refill. Otherwise, limits are reset early.
  scope :expired, -> { where(updated_at: ...2.hours.ago) }

  def self.prune!
    expired.delete_all
  end

  def self.search(params, current_user)
    q = search_attributes(params, current_user: current_user)
    q.apply_default_order(params)
  end

  # `action` is the action being limited. Usually a controller endpoint.
  # `keys` is who is being limited. Usually a [user, ip] pair, meaning the action is limited both by the user's ID and their IP.
  # `cost` is the number of points the action costs.
  # `rate` is the number of points per second that are refilled.
  # `burst` is the maximum number of points that can be saved up.
  def self.create_or_update!(action:, keys:, cost:, rate:, burst:, minimum_points: -30)
    # { key0: keys[0], ..., keyN: keys[N] }
    key_params = keys.map.with_index { |key, i| [:"key#{i}", key] }.to_h

    points = "GREATEST(:minimum_points, :burst - CASE WHEN (SELECT value FROM refused) THEN LEAST(:rate, :cost) ELSE :cost END)"

    # (created_at, updated_at, action, keyN, limited, points)
    values = keys.map.with_index { |_key, i| "(:now, :now, :action, :key#{i}, :limited, #{points})" }

    # Create or update the limit for each key. If any key doesn't have enough points, the action is refused, so charge
    # every key 1 second's worth of points instead of the cost of the call, if that's less, down to a minimum.
    #
    # `refused` doesn't see concurrent updates, so each key's own points are checked again once its row is locked.
    #
    # https://www.postgresql.org/docs/current/sql-insert.html#SQL-ON-CONFLICT
    sql = <<~SQL.squish
      WITH refused AS MATERIALIZED (
        SELECT EXISTS (
          SELECT 1
          FROM rate_limits
          WHERE
            rate_limits.action = :action
            AND rate_limits.key IN (:keys)
            AND rate_limits.points + :rate * EXTRACT(epoch FROM (:now - rate_limits.updated_at)) < :cost
        ) AS value
      )
      INSERT INTO rate_limits (created_at, updated_at, action, key, limited, points)
      VALUES #{values.join(", ")}
      ON CONFLICT (action, key) DO UPDATE SET
        updated_at = :now,
        limited = LEAST(:burst, rate_limits.points + :rate * EXTRACT(epoch FROM (:now - rate_limits.updated_at))) - :cost < 0,
        points = GREATEST(
          :minimum_points,
          LEAST(:burst, rate_limits.points + :rate * EXTRACT(epoch FROM (:now - rate_limits.updated_at))) -
            CASE
            WHEN rate_limits.points + :rate * EXTRACT(epoch FROM (:now - rate_limits.updated_at)) < :cost OR (SELECT value FROM refused) THEN LEAST(:rate, :cost)
            ELSE :cost
            END
        )
      RETURNING *
    SQL

    sql_params = {
      now: Time.zone.now,
      action: action,
      rate: rate,
      burst: burst,
      cost: cost,
      keys: keys,
      minimum_points: minimum_points,
      limited: burst - cost < 0,
      **key_params,
    }

    RateLimit.find_by_sql([sql, sql_params])
  end
end
