# frozen_string_literal: true

class AddUniqueIndexToForumTopicVisits < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def up
    # A failed CREATE INDEX CONCURRENTLY leaves an invalid index behind, so drop it before retrying.
    remove_index :forum_topic_visits, [:user_id, :forum_topic_id], algorithm: :concurrently, if_exists: true
    add_index :forum_topic_visits, [:user_id, :forum_topic_id], unique: true, algorithm: :concurrently
    remove_index :forum_topic_visits, name: :index_forum_topic_visits_on_user_id, algorithm: :concurrently, if_exists: true
    add_index :forum_topic_visits, :user_id, where: "status = 200", name: :index_forum_topic_visits_on_user_id_where_ignored, algorithm: :concurrently, if_not_exists: true
  rescue ActiveRecord::RecordNotUnique
    warn ""
    warn "-" * 40
    warn ""
    warn "Manual steps are needed to complete this migration."
    warn "Run `FIX=true script/fixes/145_dedupe_forum_topic_visits.rb`, then re-run `bin/rails db:migrate`."
    warn ""
    warn "-" * 40
    warn ""

    raise
  end

  def down
    remove_index :forum_topic_visits, name: :index_forum_topic_visits_on_user_id_where_ignored, algorithm: :concurrently, if_exists: true
    add_index :forum_topic_visits, :user_id, algorithm: :concurrently, if_not_exists: true
    remove_index :forum_topic_visits, [:user_id, :forum_topic_id], algorithm: :concurrently, if_exists: true
  end
end
