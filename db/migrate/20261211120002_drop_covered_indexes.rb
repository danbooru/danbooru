# frozen_string_literal: true

class DropCoveredIndexes < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def up
    remove_index :post_versions, :updater_id, algorithm: :concurrently, if_exists: true
    remove_index :uploads, :uploader_id, algorithm: :concurrently, if_exists: true
    remove_index :posts, :uploader_id, algorithm: :concurrently, if_exists: true
    remove_index :user_events, :user_id, algorithm: :concurrently, if_exists: true
    remove_index :comment_votes, :user_id, algorithm: :concurrently, if_exists: true
    remove_index :post_approvals, :user_id, algorithm: :concurrently, if_exists: true
    remove_index :artist_versions, :updater_id, algorithm: :concurrently, if_exists: true
    remove_index :saved_searches, :user_id, algorithm: :concurrently, if_exists: true
    remove_index :wiki_page_versions, :updater_id, algorithm: :concurrently, if_exists: true
    remove_index :mod_actions, :creator_id, algorithm: :concurrently, if_exists: true
    remove_index :post_flags, :creator_id, algorithm: :concurrently, if_exists: true
    remove_index :post_disapprovals, :user_id, algorithm: :concurrently, if_exists: true
    remove_index :forum_posts, :topic_id, algorithm: :concurrently, if_exists: true
    remove_index :forum_posts, :creator_id, algorithm: :concurrently, if_exists: true
    remove_index :favorite_groups, :created_at, algorithm: :concurrently, if_exists: true
    remove_index :tag_versions, :tag_id, algorithm: :concurrently, if_exists: true
    remove_index :forum_post_votes, :forum_post_id, algorithm: :concurrently, if_exists: true
    remove_index :user_name_change_requests, :user_id, algorithm: :concurrently, if_exists: true
    remove_index :post_appeals, :creator_id, algorithm: :concurrently, if_exists: true
    remove_index :reactions, [:model_type, :model_id], name: :index_reactions_on_model, algorithm: :concurrently, if_exists: true
    remove_index :user_feedback, :user_id, algorithm: :concurrently, if_exists: true
    remove_index :post_replacements, :creator_id, algorithm: :concurrently, if_exists: true
    remove_index :bans, :user_id, algorithm: :concurrently, if_exists: true
    remove_index :forum_topics, :creator_id, algorithm: :concurrently, if_exists: true
    remove_index :user_feedback, :creator_id, algorithm: :concurrently, if_exists: true
    remove_index :moderation_reports, :creator_id, algorithm: :concurrently, if_exists: true
  end

  def down
    add_index :post_versions, :updater_id, algorithm: :concurrently, if_not_exists: true
    add_index :uploads, :uploader_id, algorithm: :concurrently, if_not_exists: true
    add_index :posts, :uploader_id, where: "uploader_id IS NOT NULL", algorithm: :concurrently, if_not_exists: true
    add_index :user_events, :user_id, algorithm: :concurrently, if_not_exists: true
    add_index :comment_votes, :user_id, algorithm: :concurrently, if_not_exists: true
    add_index :post_approvals, :user_id, algorithm: :concurrently, if_not_exists: true
    add_index :artist_versions, :updater_id, algorithm: :concurrently, if_not_exists: true
    add_index :saved_searches, :user_id, algorithm: :concurrently, if_not_exists: true
    add_index :wiki_page_versions, :updater_id, algorithm: :concurrently, if_not_exists: true
    add_index :mod_actions, :creator_id, algorithm: :concurrently, if_not_exists: true
    add_index :post_flags, :creator_id, algorithm: :concurrently, if_not_exists: true
    add_index :post_disapprovals, :user_id, algorithm: :concurrently, if_not_exists: true
    add_index :forum_posts, :topic_id, algorithm: :concurrently, if_not_exists: true
    add_index :forum_posts, :creator_id, algorithm: :concurrently, if_not_exists: true
    add_index :favorite_groups, :created_at, algorithm: :concurrently, if_not_exists: true
    add_index :tag_versions, :tag_id, algorithm: :concurrently, if_not_exists: true
    add_index :forum_post_votes, :forum_post_id, algorithm: :concurrently, if_not_exists: true
    add_index :user_name_change_requests, :user_id, algorithm: :concurrently, if_not_exists: true
    add_index :post_appeals, :creator_id, algorithm: :concurrently, if_not_exists: true
    add_index :reactions, [:model_type, :model_id], name: :index_reactions_on_model, algorithm: :concurrently, if_not_exists: true
    add_index :user_feedback, :user_id, algorithm: :concurrently, if_not_exists: true
    add_index :post_replacements, :creator_id, algorithm: :concurrently, if_not_exists: true
    add_index :bans, :user_id, algorithm: :concurrently, if_not_exists: true
    add_index :forum_topics, :creator_id, algorithm: :concurrently, if_not_exists: true
    add_index :user_feedback, :creator_id, algorithm: :concurrently, if_not_exists: true
    add_index :moderation_reports, :creator_id, algorithm: :concurrently, if_not_exists: true
  end
end
