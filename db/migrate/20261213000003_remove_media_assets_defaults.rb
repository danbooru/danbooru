# frozen_string_literal: true

class RemoveMediaAssetsDefaults < ActiveRecord::Migration[8.1]
  def change
    change_table :media_assets, bulk: true do |t|
      t.change_default :status, from: 200, to: nil
      t.change_default :is_public, from: true, to: nil
    end
  end
end
