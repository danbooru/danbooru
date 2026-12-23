# frozen_string_literal: true

class AddDeletedIdIndexToComments < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def change
    add_index :comments, :id, where: "is_deleted = true", algorithm: :concurrently, if_not_exists: true
  end
end
