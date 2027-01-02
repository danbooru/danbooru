# frozen_string_literal: true

class RemovePostsRatingDefault < ActiveRecord::Migration[8.1]
  def change
    change_column_default :posts, :rating, from: "q", to: nil
  end
end
