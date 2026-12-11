# frozen_string_literal: true

class DropIndexPostVotesOnUserId < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def up
    remove_index :post_votes, :user_id, algorithm: :concurrently, if_exists: true
  end

  def down
    add_index :post_votes, :user_id, algorithm: :concurrently, if_not_exists: true
  end
end
