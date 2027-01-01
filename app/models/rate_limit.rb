# frozen_string_literal: true

class RateLimit < ApplicationRecord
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

    # (created_at, updated_at, action, keyN, points)
    values = keys.map.with_index { |_key, i| "(:now, :now, :action, :key#{i}, :limited, :points)" }

    # Create or update the limit for each key. If a key is already out of points, charge it 1 second's worth of points
    # instead of the cost of the call, down to a minimum.
    #
    # https://www.postgresql.org/docs/current/sql-insert.html#SQL-ON-CONFLICT
    sql = <<~SQL.squish
      INSERT INTO rate_limits (created_at, updated_at, action, key, limited, points)
      VALUES #{values.join(", ")}
      ON CONFLICT (action, key) DO UPDATE SET
        updated_at = :now,
        limited = LEAST(:burst, rate_limits.points + :rate * EXTRACT(epoch FROM (:now - rate_limits.updated_at))) - :cost < 0,
        points =
          CASE
          WHEN rate_limits.points + :rate * EXTRACT(epoch FROM (:now - rate_limits.updated_at)) < 0 THEN
            GREATEST(:minimum_points, LEAST(:burst, rate_limits.points + :rate * EXTRACT(epoch FROM (:now - rate_limits.updated_at))) - :rate)
          ELSE
            GREATEST(:minimum_points, LEAST(:burst, rate_limits.points + :rate * EXTRACT(epoch FROM (:now - rate_limits.updated_at))) - :cost)
          END
      RETURNING *
    SQL

    points = [burst - cost, minimum_points].max

    sql_params = {
      now: Time.zone.now,
      action: action,
      rate: rate,
      burst: burst,
      cost: cost,
      points: points,
      minimum_points: minimum_points,
      limited: points < 0,
      **key_params,
    }

    RateLimit.find_by_sql([sql, sql_params])
  end
end
