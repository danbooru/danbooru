# frozen_string_literal: true

class ReplaceErrorIndexOnUploads < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def up
    add_index :uploads, :error, name: :index_uploads_on_error_trgm, using: :gin, opclass: :gin_trgm_ops, where: "error IS NOT NULL", algorithm: :concurrently, if_not_exists: true
    remove_index :uploads, name: :index_uploads_on_error, algorithm: :concurrently, if_exists: true
  end

  def down
    add_index :uploads, :error, name: :index_uploads_on_error, where: "error IS NOT NULL", algorithm: :concurrently, if_not_exists: true
    remove_index :uploads, name: :index_uploads_on_error_trgm, algorithm: :concurrently, if_exists: true
  end
end
