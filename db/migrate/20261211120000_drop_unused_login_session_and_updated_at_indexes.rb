# frozen_string_literal: true

class DropUnusedLoginSessionAndUpdatedAtIndexes < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def up
    remove_index :media_assets, :updated_at, algorithm: :concurrently, if_exists: true
    remove_index :user_events, :updated_at, algorithm: :concurrently, if_exists: true
    remove_index :login_sessions, [:updated_at, :id], algorithm: :concurrently, if_exists: true
    remove_index :login_sessions, [:last_seen_at, :id], algorithm: :concurrently, if_exists: true
    remove_index :login_sessions, [:created_at, :id], algorithm: :concurrently, if_exists: true
    remove_index :login_sessions, :status, algorithm: :concurrently, if_exists: true
    remove_index :email_addresses, :normalized_address, name: :index_email_addresses_on_normalized_address, algorithm: :concurrently, if_exists: true
  end

  def down
    add_index :media_assets, :updated_at, algorithm: :concurrently, if_not_exists: true
    add_index :user_events, :updated_at, algorithm: :concurrently, if_not_exists: true
    add_index :login_sessions, [:updated_at, :id], algorithm: :concurrently, if_not_exists: true
    add_index :login_sessions, [:last_seen_at, :id], algorithm: :concurrently, if_not_exists: true
    add_index :login_sessions, [:created_at, :id], algorithm: :concurrently, if_not_exists: true
    add_index :login_sessions, :status, algorithm: :concurrently, if_not_exists: true
    add_index :email_addresses, :normalized_address, name: :index_email_addresses_on_normalized_address, algorithm: :concurrently, if_not_exists: true
  end
end
