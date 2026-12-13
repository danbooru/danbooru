# frozen_string_literal: true

class RemoveAppLevelColumnDefaults < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def change
    change_column_default :uploads, :status, from: "pending", to: nil
    change_column_default :upload_media_assets, :status, from: 0, to: nil
    change_column_default :media_metadata, :metadata, from: "{}", to: nil
    change_column_default :bulk_update_requests, :status, from: "pending", to: nil
    change_column_default :favorite_groups, :is_public, from: true, to: nil
    change_column_default :forum_topic_visits, :status, from: 0, to: nil
    change_column_default :ip_bans, :category, from: 0, to: nil
    change_column_default :moderation_reports, :status, from: 0, to: nil
    change_column_default :news_updates, :duration, from: "14 days", to: nil
    change_column_default :pools, :category, from: "series", to: nil
    change_column_default :post_appeals, :status, from: 0, to: nil
    change_column_default :post_flags, :status, from: 0, to: nil
    change_column_default :tag_aliases, :status, from: "active", to: nil
    change_column_default :tag_implications, :status, from: "active", to: nil
    change_column_default :user_upgrades, :payment_processor, from: 0, to: nil

    change_table :email_addresses, bulk: true do |t|
      t.change_default :is_verified, from: false, to: nil
      t.change_default :is_deliverable, from: true, to: nil
    end

    change_table :forum_topics, bulk: true do |t|
      t.change_default :category_id, from: 0, to: nil
      t.change_default :min_level, from: 0, to: nil
    end

    change_table :site_credentials, bulk: true do |t|
      t.change_default :is_enabled, from: true, to: nil
      t.change_default :is_public, from: true, to: nil
      t.change_default :status, from: 0, to: nil
    end
  end
end
