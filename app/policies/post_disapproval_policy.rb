# frozen_string_literal: true

class PostDisapprovalPolicy < ApplicationPolicy
  alias_method :post_disapproval, :record

  def create?
    current_user.is_approver? && unbanned?
  end

  def can_view_creator?
    current_user.is_moderator? || post_disapproval.user_id == current_user.id
  end

  def can_search_creator?
    current_user.is_moderator?
  end

  def permitted_attributes_for_create
    [:post_id, :reason, :message]
  end

  def permitted_attributes_for_update
    [:reason, :message]
  end

  def edit?
    update?
  end

  def update?
    unbanned? && post_disapproval.post.in_modqueue? && post_disapproval.user_id == current_user.id
  end

  def searchable_attributes
    %i[id created_at updated_at message reason post user]
  end

  def api_attributes
    attributes = super
    attributes -= [:user_id] unless can_view_creator?
    attributes
  end

  def visible_for_search(disapprovals, attribute)
    case attribute
    in :user | :user_id if !can_search_creator?
      disapprovals.where(user: current_user)
    else
      disapprovals
    end
  end
end
