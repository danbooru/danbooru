# frozen_string_literal: true

class AddCommitColumnsToMediaMetadata < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def up
    execute "SET statement_timeout = 0"

    # Give up instead of blocking every query on media_metadata if the lock is held by a long-running query. Rerun the
    # migration if it fails.
    execute "SET lock_timeout = '5s'"

    change_table :media_metadata, bulk: true do |t|
      t.string :commit_hash unless t.column_exists?(:commit_hash)
      t.datetime :committed_at unless t.column_exists?(:committed_at)
    end

    # Building the index concurrently waits for older transactions to finish, which shouldn't time out.
    execute "SET lock_timeout = 0"

    # A failed concurrent build leaves behind an invalid index, which `if_not_exists` would skip.
    invalid = select_value(<<~SQL.squish)
      SELECT 1 FROM pg_index WHERE indexrelid = to_regclass('public.index_media_metadata_on_committed_at') AND NOT indisvalid
    SQL
    remove_index :media_metadata, name: :index_media_metadata_on_committed_at, algorithm: :concurrently if invalid

    add_index :media_metadata, :committed_at, algorithm: :concurrently, if_not_exists: true
  end

  def down
    remove_index :media_metadata, :committed_at, algorithm: :concurrently, if_exists: true
    change_table :media_metadata, bulk: true do |t|
      t.remove :committed_at if t.column_exists?(:committed_at)
      t.remove :commit_hash if t.column_exists?(:commit_hash)
    end
  end
end
