# frozen_string_literal: true

class AddUserIdAndStatusIndexToForumTopicVisits < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def up
    add_index :forum_topic_visits, [:user_id, :status], where: "status != 0", algorithm: :concurrently, if_not_exists: true
    remove_index :forum_topic_visits, name: :index_forum_topic_visits_on_user_id_where_ignored, algorithm: :concurrently, if_exists: true
  end

  def down
    add_index :forum_topic_visits, :user_id, where: "status = 200", name: :index_forum_topic_visits_on_user_id_where_ignored, algorithm: :concurrently, if_not_exists: true
    remove_index :forum_topic_visits, [:user_id, :status], algorithm: :concurrently, if_exists: true
  end
end
