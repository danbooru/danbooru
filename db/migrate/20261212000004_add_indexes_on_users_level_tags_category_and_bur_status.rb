# frozen_string_literal: true

class AddIndexesOnUsersLevelTagsCategoryAndBurStatus < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def change
    add_index :users, :level, algorithm: :concurrently, if_not_exists: true
    add_index :tags, [:category, :post_count, :id], algorithm: :concurrently, if_not_exists: true
    add_index :bulk_update_requests, :status, algorithm: :concurrently, if_not_exists: true
  end
end
