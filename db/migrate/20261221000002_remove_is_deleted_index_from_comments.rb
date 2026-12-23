# frozen_string_literal: true

class RemoveIsDeletedIndexFromComments < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def up
    remove_index :comments, :is_deleted, algorithm: :concurrently, if_exists: true
  end

  def down
    add_index :comments, :is_deleted, where: "is_deleted = true", algorithm: :concurrently, if_not_exists: true
  end
end
