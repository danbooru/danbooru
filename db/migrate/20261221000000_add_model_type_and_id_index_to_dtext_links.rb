# frozen_string_literal: true

class AddModelTypeAndIdIndexToDtextLinks < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def change
    add_index :dtext_links, [:model_type, :id], algorithm: :concurrently, if_not_exists: true
  end
end
