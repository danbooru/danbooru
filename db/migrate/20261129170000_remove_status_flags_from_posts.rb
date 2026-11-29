# frozen_string_literal: true

class RemoveStatusFlagsFromPosts < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def up
    # Give up instead of blocking every query on the posts table if the lock is held by a long-running query. Rerun the
    # migration if it fails.
    execute "SET lock_timeout = '5s'"

    # Replaced by the status column. Dropping the columns also drops their indexes.
    execute "ALTER TABLE posts DROP COLUMN IF EXISTS is_pending, DROP COLUMN IF EXISTS is_flagged, DROP COLUMN IF EXISTS is_deleted"
  end

  def down
    execute <<~SQL.squish
      ALTER TABLE posts
        ADD COLUMN IF NOT EXISTS is_pending boolean NOT NULL DEFAULT false,
        ADD COLUMN IF NOT EXISTS is_flagged boolean NOT NULL DEFAULT false,
        ADD COLUMN IF NOT EXISTS is_deleted boolean NOT NULL DEFAULT false
    SQL

    execute "SET statement_timeout = 0"
    execute "SET lock_timeout = 0"

    # Restore the flags from the status in batches, so each batch is committed separately. Active posts already have all
    # three flags false. 1 = pending, 2 = flagged, 3 = appealed, 4 = deleted.
    max_id = select_value("SELECT MAX(id) FROM posts").to_i
    (0..max_id).step(10_000) do |start_id|
      exec_update(<<~SQL.squish, "Restore post flags", [start_id, start_id + 10_000])
        UPDATE posts SET is_pending = (status = 1), is_flagged = (status = 2), is_deleted = (status IN (3, 4))
        WHERE id >= $1 AND id < $2 AND status != 0
      SQL
    end

    add_index :posts, :is_pending, where: "is_pending = true", algorithm: :concurrently, if_not_exists: true
    add_index :posts, :is_flagged, where: "is_flagged = true", algorithm: :concurrently, if_not_exists: true
    add_index :posts, :is_deleted, where: "is_deleted = true", algorithm: :concurrently, if_not_exists: true
  end
end
