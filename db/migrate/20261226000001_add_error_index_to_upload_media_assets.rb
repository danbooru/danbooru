# frozen_string_literal: true

class AddErrorIndexToUploadMediaAssets < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def change
    add_index :upload_media_assets, :error, name: :index_upload_media_assets_on_error_trgm, using: :gin, opclass: :gin_trgm_ops, where: "error IS NOT NULL", algorithm: :concurrently, if_not_exists: true
  end
end
