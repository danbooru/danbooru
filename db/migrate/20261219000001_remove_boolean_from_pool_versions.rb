# frozen_string_literal: true

class RemoveBooleanFromPoolVersions < ActiveRecord::Migration[8.1]
  def change
    remove_column :pool_versions, :boolean, :boolean, default: false, null: false, if_exists: true
  end
end
