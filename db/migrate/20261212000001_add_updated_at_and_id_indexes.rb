# frozen_string_literal: true

class AddUpdatedAtAndIdIndexes < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def up
    add_index :artist_commentaries, [:updated_at, :id], algorithm: :concurrently, if_not_exists: true
    add_index :artist_urls, [:updated_at, :id], algorithm: :concurrently, if_not_exists: true
    add_index :artist_versions, [:updated_at, :id], algorithm: :concurrently, if_not_exists: true
    add_index :artists, [:updated_at, :id], algorithm: :concurrently, if_not_exists: true
    add_index :comments, [:updated_at, :id], algorithm: :concurrently, if_not_exists: true
    add_index :note_versions, [:updated_at, :id], algorithm: :concurrently, if_not_exists: true
    add_index :notes, [:updated_at, :id], algorithm: :concurrently, if_not_exists: true
    add_index :pool_versions, [:updated_at, :id], algorithm: :concurrently, if_not_exists: true
    add_index :tags, [:updated_at, :id], algorithm: :concurrently, if_not_exists: true
    add_index :wiki_page_versions, [:updated_at, :id], algorithm: :concurrently, if_not_exists: true

    # Replaced by the index on (updated_at, id). Production never had it.
    remove_index :pool_versions, :updated_at, algorithm: :concurrently, if_exists: true
  end

  def down
    add_index :pool_versions, :updated_at, algorithm: :concurrently, if_not_exists: true

    remove_index :artist_commentaries, [:updated_at, :id], algorithm: :concurrently, if_exists: true
    remove_index :artist_urls, [:updated_at, :id], algorithm: :concurrently, if_exists: true
    remove_index :artist_versions, [:updated_at, :id], algorithm: :concurrently, if_exists: true
    remove_index :artists, [:updated_at, :id], algorithm: :concurrently, if_exists: true
    remove_index :comments, [:updated_at, :id], algorithm: :concurrently, if_exists: true
    remove_index :note_versions, [:updated_at, :id], algorithm: :concurrently, if_exists: true
    remove_index :notes, [:updated_at, :id], algorithm: :concurrently, if_exists: true
    remove_index :pool_versions, [:updated_at, :id], algorithm: :concurrently, if_exists: true
    remove_index :tags, [:updated_at, :id], algorithm: :concurrently, if_exists: true
    remove_index :wiki_page_versions, [:updated_at, :id], algorithm: :concurrently, if_exists: true
  end
end
