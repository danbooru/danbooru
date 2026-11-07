# frozen_string_literal: true

class AddTOTPLastUsedAtToUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :totp_last_used_at, :datetime, null: true
  end
end
