# frozen_string_literal: true

class CommentPolicy < ApplicationPolicy
  alias_method :comment, :record

  def create?
    unbanned? && !comment.post&.banblocked?(current_user)
  end

  def update?
    unbanned? && (current_user.is_moderator? || (comment.creator == current_user && !comment.is_deleted_was))
  end

  def reportable?
    unbanned? && comment.creator_id != current_user.id && !comment.creator.is_moderator? && !comment.is_deleted? && comment.created_at.after?(1.year.ago)
  end

  def can_sticky_comment?
    current_user.is_moderator?
  end

  def can_see_deleted?
    current_user.is_moderator?
  end

  # Whether the comment can be shown in the /comments.atom feed. Feed entries show the comment's creator, its body, and
  # the post's thumbnail, so the user has to be able to see all of them.
  def show_in_feed?
    policy(comment.post).visible? && (!comment.is_deleted? || can_see_deleted?)
  end

  def can_see_updater_notice?
    current_user.is_moderator?
  end

  def can_see_creator?
    !comment.is_deleted? || can_see_deleted? || comment.creator_id == current_user.id
  end

  def reply?
    !comment.is_deleted?
  end

  def rate_limit_for_create(**_options)
    if comment.invalid?
      { action: "comments:create:invalid", rate: 1.0 / 1.second, burst: 1 }
    elsif current_user.comments.exists?(created_at: ..24.hours.ago)
      { rate: 1.0 / 1.minute, burst: 3 }
    else
      { rate: 1.0 / 2.minutes, burst: 2 }
    end
  end

  def permitted_attributes_for_create
    [:body, :post_id, :do_not_bump_post, (:is_sticky if can_sticky_comment?)].compact
  end

  def permitted_attributes_for_update
    [:body, :is_deleted, (:is_sticky if can_sticky_comment?)].compact
  end

  def searchable_attributes
    %i[id created_at updated_at is_deleted is_sticky do_not_bump_post body score post creator updater]
  end

  def api_attributes
    attributes = super
    attributes -= [:creator_id] unless can_see_creator?
    attributes -= [:updater_id, :body, :score, :do_not_bump_post, :is_sticky] if comment.is_deleted? && !can_see_deleted?
    attributes
  end

  def visible_for_search(comments, attribute)
    case attribute
    in :creator | :creator_id if !can_see_deleted?
      comments.where(creator: current_user, is_deleted: true).or(comments.undeleted)
    in :updater | :updater_id | :body | :score | :do_not_bump_post | :is_sticky if !can_see_deleted?
      comments.undeleted
    else
      comments
    end
  end

  alias_method :undelete?, :update?
end
