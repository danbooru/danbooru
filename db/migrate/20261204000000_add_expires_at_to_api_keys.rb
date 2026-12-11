# frozen_string_literal: true

class AddExpiresAtToApiKeys < ActiveRecord::Migration[8.1]
  def change
    # When the key stops working. Null means it never expires.
    add_column :api_keys, :expires_at, :datetime, if_not_exists: true
  end
end
