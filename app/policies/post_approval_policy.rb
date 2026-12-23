# frozen_string_literal: true

class PostApprovalPolicy < ApplicationPolicy
  def create?
    unbanned? && user.is_approver?
  end

  # True if the user can approve the post now, or undelete it if it's deleted.
  def can_approve_post?(post) #: bool
    return false if !create? || post.is_active?
    return false if post.uploader_id == user.id && !can_approve_own_uploads?
    return false if post.approved_by?(user) && !can_approve_same_post_twice?
    true
  end

  def can_approve_own_uploads?
    user.is_admin?
  end

  def can_approve_same_post_twice?
    user.is_admin?
  end

  def searchable_attributes
    %i[id created_at updated_at user post]
  end
end
