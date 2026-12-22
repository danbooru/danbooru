class AddUpdatedAtIndexToMediaAssets < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def change
    add_index :media_assets, :updated_at, algorithm: :concurrently, if_not_exists: true
  end
end
