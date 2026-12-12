# frozen_string_literal: true

class DropUserSessions < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def up
    remove_index :user_events, :user_session_id, algorithm: :concurrently, if_exists: true

    remove_foreign_key :user_events, :user_sessions, if_exists: true
    drop_table :user_sessions, if_exists: true
  end

  # The table comes back empty, so the foreign key can't be validated against old user events.
  def down
    create_table :user_sessions, if_not_exists: true do |t|
      t.timestamps
      t.inet :ip_addr, null: false
      t.string :session_id, null: false
      t.string :user_agent
    end

    add_index :user_sessions, :created_at, if_not_exists: true
    add_index :user_sessions, :ip_addr, if_not_exists: true
    add_index :user_sessions, :session_id, if_not_exists: true
    add_index :user_sessions, :updated_at, if_not_exists: true

    add_foreign_key :user_events, :user_sessions, deferrable: :deferred, validate: false, if_not_exists: true

    add_index :user_events, :user_session_id, algorithm: :concurrently, if_not_exists: true
  end
end
