# frozen_string_literal: true

class RemoveUserSessionIdFromUserEvents < ActiveRecord::Migration[8.1]
  def up
    remove_column :user_events, :user_session_id, if_exists: true
  end

  def down
    add_column :user_events, :user_session_id, :integer, if_not_exists: true
  end
end
