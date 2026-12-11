# frozen_string_literal: true

# Run `script/fixes/147_merge_duplicate_saved_searches.rb` with FIX=true first, or this will fail on the existing
# duplicates. If it fails, drop the invalid index with `DROP INDEX CONCURRENTLY index_saved_searches_on_user_id_and_query`
# before rerunning it.
class AddUniqueIndexOnSavedSearchesUserIdAndQuery < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def change
    add_index :saved_searches, [:user_id, :query], unique: true, algorithm: :concurrently, if_not_exists: true

    # The new index covers lookups by user_id alone.
    remove_index :saved_searches, :user_id, algorithm: :concurrently, if_exists: true
  end
end
