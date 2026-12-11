# frozen_string_literal: true

class ResyncSchemaWithStructure < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def up
    remove_index :posts, name: :index_posts_on_mpixels, algorithm: :concurrently, if_exists: true

    # Rate-limited requests wait behind this lock, so give up before they time out. Rerun the migration if it fails.
    execute "SET lock_timeout = '1s'"
    execute "ALTER SEQUENCE rate_limits_id_seq SET UNLOGGED"

    execute "SET lock_timeout = '5s'"
    execute "ALTER TABLE good_jobs ALTER COLUMN finished_at SET STATISTICS 1000"

    execute "SET lock_timeout = '1s'"
    rename_constraint :artists, :artists_is_active_not_null, :artists_is_deleted_not_null
    rename_constraint :artist_versions, :artist_versions_is_active_not_null, :artist_versions_is_deleted_not_null
    rename_constraint :bans, :bans_expires_at_not_null, :bans_duration_not_null
    execute "SET lock_timeout = 0"
  end

  def down
    execute "SET lock_timeout = '1s'"
    execute "ALTER SEQUENCE rate_limits_id_seq SET LOGGED"
    execute "SET lock_timeout = 0"
  end

  private

  def rename_constraint(table, old_name, new_name)
    return unless select_value("SELECT 1 FROM pg_constraint WHERE conrelid = $1::regclass AND conname = $2", nil, [table.to_s, old_name.to_s])

    execute "ALTER TABLE #{table} RENAME CONSTRAINT #{old_name} TO #{new_name}"
  end
end
