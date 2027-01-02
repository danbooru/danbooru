# frozen_string_literal: true

class ForumTopicVisit < ApplicationRecord
  attribute :id, :id

  belongs_to :user
  belongs_to :forum_topic

  # normal: read if the topic was read or the whole forum was marked as read after the topic was last updated.
  # unread: unread until the topic is viewed again, or the whole forum is marked as read.
  # ignored: always read.
  enum :status, {
    normal: 0,
    unread: 100,
    ignored: 200,
  }, validate: true, default: :normal

  def self.prune!(user)
    where("user_id = ? and last_read_at < ?", user.id, user.last_forum_read_at).where.not(status: :ignored).delete_all
  end

  def self.search(params, current_user)
    q = search_attributes(params, current_user: current_user)
    q.apply_default_order(params)
  end

  def self.available_includes
    [:forum_topic]
  end
end
