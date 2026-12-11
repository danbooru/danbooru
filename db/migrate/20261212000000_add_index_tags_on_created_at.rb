# frozen_string_literal: true

class AddIndexTagsOnCreatedAt < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def up
    add_index :tags, :created_at, algorithm: :concurrently, if_not_exists: true
  end

  def down
    remove_index :tags, :created_at, algorithm: :concurrently, if_exists: true
  end
end
