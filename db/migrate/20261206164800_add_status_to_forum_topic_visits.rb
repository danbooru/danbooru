# frozen_string_literal: true

class AddStatusToForumTopicVisits < ActiveRecord::Migration[8.1]
  def change
    add_column :forum_topic_visits, :status, :integer, null: false, default: 0
  end
end
