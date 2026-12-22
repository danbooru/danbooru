# frozen_string_literal: true

class BulkUpdateRequestPolicy < ApplicationPolicy
  alias_method :bulk_update_request, :record

  def show?
    if bulk_update_request.forum_post.present?
      policy(bulk_update_request.forum_post).show?
    elsif bulk_update_request.forum_topic.present?
      policy(bulk_update_request.forum_topic).show? && (!bulk_update_request.forum_topic.is_deleted? || current_user.is_moderator?)
    else
      true
    end
  end

  def create?
    unbanned? && (bulk_update_request.forum_topic.blank? || policy(bulk_update_request.forum_topic).reply?)
  end

  def update?
    return false if !unbanned? || !show? || bulk_update_request.is_approved?

    current_user.is_admin? || (bulk_update_request.user_id == current_user.id && !bulk_update_request.has_too_many_votes_to_edit?)
  end

  # A cheap estimate based on the tags' current state, used to show the Approve button and for the can_approve
  # search. The real check is done by `BulkUpdateRequest#approve!`, which checks each line after simulating the lines
  # before it, since an earlier line can change what a later line needs.
  def approve?(tags: nil)
    return false if !unbanned? || !show? || bulk_update_request.is_approved?

    current_user.level >= bulk_update_request.approval_level(tags:)
  end

  def destroy?(tags: nil)
    return false if !unbanned? || !show? || bulk_update_request.is_approved?

    bulk_update_request.is_pending? && (bulk_update_request.user_id == current_user.id || (current_user.is_moderator? && approve?(tags:)))
  end

  def can_update_forum?
    current_user.is_admin?
  end

  # Creating a BUR also creates a forum topic or post, so for non-Builders it's counted against the forum limits.
  def rate_limit_for_create(**options)
    if bulk_update_request.invalid? || current_user.is_builder?
      rate_limit_for_write(**options)
    elsif bulk_update_request.forum_topic.present?
      policy(ForumPost).valid_create_rate_limit
    else
      policy(ForumTopic).valid_create_rate_limit
    end
  end

  def rate_limit_for_write(**_options)
    if bulk_update_request.invalid?
      { action: "bulk_update_requests:write:invalid", rate: 1.0 / 1.second, burst: 1 }
    elsif current_user.is_admin?
      { action: "bulk_update_requests:write", rate: 1.0 / 1.second, burst: 50 }
    elsif current_user.is_builder?
      { action: "bulk_update_requests:write", rate: 1.0 / 1.minute, burst: 20 }
    elsif current_user.bulk_update_requests.exists?(created_at: ..4.hours.ago)
      { action: "bulk_update_requests:write", rate: 1.0 / 1.minute, burst: 20 }
    else
      { action: "bulk_update_requests:write", rate: 1.0 / 1.minute, burst: 5 }
    end
  end

  def permitted_attributes_for_create
    [:script, :title, :reason, :forum_topic_id]
  end

  def permitted_attributes_for_update
    if can_update_forum?
      [:script, :forum_topic_id, :forum_post_id]
    else
      [:script]
    end
  end

  def visible(relation)
    visible_topics = current_user.is_moderator? ? ForumTopic.visible(current_user) : ForumTopic.visible(current_user).undeleted
    with_post = relation.where(forum_post: ForumPost.visible(current_user))
    without_post = relation.where(forum_post_id: nil, forum_topic: visible_topics)
    without_forum = relation.where(forum_post_id: nil, forum_topic_id: nil)

    with_post.or(without_post).or(without_forum)
  end

  def searchable_attributes
    %i[id created_at updated_at script tags user forum_topic forum_post approver]
  end
end
