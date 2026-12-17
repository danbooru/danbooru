# frozen_string_literal: true

# Deploy 12-character file keys everywhere before running this.
class RemoveFileKeyIndexFromMediaAssets < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def change
    remove_index :media_assets, :file_key, unique: true, algorithm: :concurrently, if_exists: true
  end
end
