# frozen_string_literal: true

class ForumTopicPolicy < ApplicationPolicy
  def index?
    true
  end

  def show?
    # Use the saved level if the topic is being changed to an invalid level, which fails validation.
    min_level = record.min_level_id || ForumTopic.min_levels[record.min_level_in_database]
    current_user.level >= min_level
  end

  def create?
    unbanned? && (moderate? || !record.is_a?(ForumTopic) || record.category != "Contests")
  end

  def update?
    return false unless unbanned? && show?
    return true if current_user.is_moderator?
    return false if record.category_changed? && (record.category == "Contests" || record.category_was == "Contests")

    record.creator_id == current_user.id && !record.is_locked? && !record.is_deleted?
  end

  def destroy?
    unbanned? && show? && !record.is_deleted? && current_user.is_moderator?
  end

  def undelete?
    unbanned? && show? && record.is_deleted? && current_user.is_moderator?
  end

  def mark_all_as_read?
    !current_user.is_anonymous?
  end

  def reply?
    show? && (current_user.is_moderator? || !record.is_locked?)
  end

  def moderate?
    current_user.is_moderator?
  end

  def rate_limit_for_create(**_options)
    if record.invalid?
      { action: "forum_topics:create:invalid", rate: 1.0 / 1.second, burst: 5 }
    else
      valid_create_rate_limit
    end
  end

  # The rate limit for creating a valid topic. Also used for BURs, which create a topic.
  def valid_create_rate_limit
    if current_user.forum_topics.exists?(created_at: ..24.hours.ago)
      { action: "forum_topics:create", rate: 1.0 / 1.minute, burst: 2 }
    else
      { action: "forum_topics:create", rate: 1.0 / 3.minutes, burst: 1 }
    end
  end

  def permitted_categories
    if moderate?
      ForumTopic.categories.keys
    elsif record.category_in_database == "Contests"
      ["Contests"]
    else
      ForumTopic.categories.keys - ["Contests"]
    end
  end

  def permitted_attributes
    [
      :title, :category, :category_id, { original_post_attributes: [:id, :body] },
      ([:is_sticky, :is_locked, :min_level] if moderate?),
    ].compact.flatten
  end

  def html_data_attributes
    super + [:is_read?]
  end

  def visible(relation)
    relation.where(min_level: ..current_user.level)
  end

  def searchable_attributes
    %i[id created_at updated_at is_sticky is_locked is_deleted category min_level title response_count creator updater forum_posts bulk_update_requests tag_aliases tag_implications]
  end
end
