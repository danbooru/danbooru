# frozen_string_literal: true

class FixPostAndPoolVersionsIndexes < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def up
    remove_index :pool_versions, :added_post_ids, algorithm: :concurrently, if_exists: true
    add_index :pool_versions, :added_post_ids, using: :gin, algorithm: :concurrently, if_not_exists: true

    remove_index :pool_versions, :removed_post_ids, algorithm: :concurrently, if_exists: true
    add_index :pool_versions, :removed_post_ids, using: :gin, algorithm: :concurrently, if_not_exists: true

    # Production already has GIN indexes on these, so only replace btree indexes.
    remove_index :post_versions, :added_tags, algorithm: :concurrently if btree_index?(:post_versions, "index_post_versions_on_added_tags")
    add_index :post_versions, :added_tags, using: :gin, algorithm: :concurrently, if_not_exists: true

    remove_index :post_versions, :removed_tags, algorithm: :concurrently if btree_index?(:post_versions, "index_post_versions_on_removed_tags")
    add_index :post_versions, :removed_tags, using: :gin, algorithm: :concurrently, if_not_exists: true

    # Production never had these.
    remove_index :pool_versions, :created_at, algorithm: :concurrently, if_exists: true
    remove_index :pool_versions, :description_changed, algorithm: :concurrently, if_exists: true
    remove_index :pool_versions, :name_changed, algorithm: :concurrently, if_exists: true
    remove_index :pool_versions, :post_ids, algorithm: :concurrently, if_exists: true
    remove_index :post_versions, :parent_changed, algorithm: :concurrently, if_exists: true
    remove_index :post_versions, :rating_changed, algorithm: :concurrently, if_exists: true
    remove_index :post_versions, :source_changed, algorithm: :concurrently, if_exists: true
  end

  # Leaves the GIN indexes on post_versions in place, since production had them before this migration.
  def down
    add_index :pool_versions, :created_at, algorithm: :concurrently, if_not_exists: true
    add_index :pool_versions, :description_changed, algorithm: :concurrently, if_not_exists: true
    add_index :pool_versions, :name_changed, algorithm: :concurrently, if_not_exists: true
    add_index :pool_versions, :post_ids, algorithm: :concurrently, if_not_exists: true
    add_index :post_versions, :parent_changed, algorithm: :concurrently, if_not_exists: true
    add_index :post_versions, :rating_changed, algorithm: :concurrently, if_not_exists: true
    add_index :post_versions, :source_changed, algorithm: :concurrently, if_not_exists: true

    remove_index :pool_versions, :added_post_ids, algorithm: :concurrently, if_exists: true
    add_index :pool_versions, :added_post_ids, algorithm: :concurrently, if_not_exists: true

    remove_index :pool_versions, :removed_post_ids, algorithm: :concurrently, if_exists: true
    add_index :pool_versions, :removed_post_ids, algorithm: :concurrently, if_not_exists: true
  end

  private

  def btree_index?(table, name)
    indexes(table).any? { |index| index.name == name && index.using == :btree }
  end
end
