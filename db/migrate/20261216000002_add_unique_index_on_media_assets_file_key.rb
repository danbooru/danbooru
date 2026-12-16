# frozen_string_literal: true

# Run `script/fixes/148_regenerate_media_asset_file_keys.rb` with FIX=true first. If this fails, drop the invalid index
# with `DROP INDEX CONCURRENTLY index_media_assets_on_file_key` before rerunning it.
class AddUniqueIndexOnMediaAssetsFileKey < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def change
    add_index :media_assets, :file_key, unique: true, algorithm: :concurrently, if_not_exists: true
  end
end
