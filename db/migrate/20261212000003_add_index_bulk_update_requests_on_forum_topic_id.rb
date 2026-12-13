# frozen_string_literal: true

class AddIndexBulkUpdateRequestsOnForumTopicId < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def change
    add_index :bulk_update_requests, :forum_topic_id, algorithm: :concurrently, if_not_exists: true
  end
end
