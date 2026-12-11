# frozen_string_literal: true

class DropIndexAITagsOnScore < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def up
    remove_index :ai_tags, :score, algorithm: :concurrently, if_exists: true
  end

  def down
    add_index :ai_tags, :score, algorithm: :concurrently, if_not_exists: true
  end
end
