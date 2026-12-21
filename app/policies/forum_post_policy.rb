# frozen_string_literal: true

class ForumPostPolicy < ApplicationPolicy
  def index?
    true
  end

  def show?
    policy(record.topic).show? && (!record.is_deleted? || show_deleted?)
  end

  def create?
    unbanned? && (record.topic.nil? || policy(record.topic).reply?)
  end

  def update?
    unbanned? && show? && (current_user.is_moderator? || (record.creator_id == current_user.id && !record.topic.is_locked?))
  end

  def destroy?
    unbanned? && show? && !record.is_deleted? && current_user.is_moderator?
  end

  def undelete?
    unbanned? && show? && record.is_deleted? && !record.topic.is_deleted? && current_user.is_moderator?
  end

  def reply?
    policy(record.topic).reply?
  end

  def votable?
    unbanned? && show? && record.bulk_update_request.present? && record.bulk_update_request.is_pending?
  end

  def reportable?
    unbanned? && show? && record.creator_id != current_user.id && !record.creator.is_moderator? && record.created_at.after?(1.year.ago)
  end

  def show_deleted?
    current_user.is_moderator?
  end

  def can_see_updater_notice?
    current_user.is_moderator?
  end

  def rate_limit_for_create(**_options)
    if record.invalid?
      { action: "forum_posts:create:invalid", rate: 1.0 / 1.second, burst: 1 }
    else
      valid_create_rate_limit
    end
  end

  # The rate limit for creating a valid post. Also used for BURs, which create a post.
  def valid_create_rate_limit
    if current_user.is_builder?
      { action: "forum_posts:create", rate: 1.0 / 1.minute, burst: 10 }
    elsif current_user.forum_posts.exists?(created_at: ..24.hours.ago)
      { action: "forum_posts:create", rate: 1.0 / 1.minute, burst: 3 }
    else
      { action: "forum_posts:create", rate: 1.0 / 2.minutes, burst: 2 }
    end
  end

  def permitted_attributes_for_create
    [:body, :topic_id]
  end

  def permitted_attributes_for_update
    [:body]
  end

  def html_data_attributes
    super + [[:topic, :is_deleted?]]
  end

  def visible(relation)
    if show_deleted?
      relation.where(topic_id: ForumTopic.visible(current_user))
    else
      relation.undeleted.where(topic_id: ForumTopic.visible(current_user))
    end
  end

  def searchable_attributes
    %i[id created_at updated_at is_deleted body creator updater topic dtext_links votes tag_alias tag_implication bulk_update_request]
  end
end
