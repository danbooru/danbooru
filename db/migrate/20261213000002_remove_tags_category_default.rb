# frozen_string_literal: true

class RemoveTagsCategoryDefault < ActiveRecord::Migration[8.1]
  def change
    change_column_default :tags, :category, from: 0, to: nil
  end
end
