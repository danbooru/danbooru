# frozen_string_literal: true

class AddStatusToPosts < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def up
    execute "SET statement_timeout = 0"

    # Give up instead of blocking every query on the posts table if the lock is held by a long-running query. Rerun the
    # migration if it fails.
    execute "SET lock_timeout = '5s'"

    # The post's moderation state: 0 = active, 1 = pending, 2 = flagged, 3 = appealed, 4 = deleted. Replaces the
    # is_pending, is_flagged, and is_deleted flags.
    add_column :posts, :status, :integer, null: false, default: 0, if_not_exists: true

    # Building the index concurrently waits for older transactions to finish, which shouldn't time out.
    execute "SET lock_timeout = 0"

    # A failed concurrent build leaves behind an invalid index, which `if_not_exists` would skip.
    invalid = select_value(<<~SQL.squish)
      SELECT 1 FROM pg_index WHERE indexrelid = to_regclass('public.index_posts_on_status') AND NOT indisvalid
    SQL
    remove_index :posts, name: :index_posts_on_status, algorithm: :concurrently if invalid

    add_index :posts, :status, where: "status != 0", algorithm: :concurrently, if_not_exists: true
  end

  def down
    remove_index :posts, :status, algorithm: :concurrently, if_exists: true
    remove_column :posts, :status, if_exists: true
  end
end
