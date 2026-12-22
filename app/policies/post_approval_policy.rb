# frozen_string_literal: true

class PostApprovalPolicy < ApplicationPolicy
  def create?
    unbanned? && current_user.is_approver?
  end

  def can_approve_own_uploads?
    current_user.is_admin?
  end

  def can_approve_same_post_twice?
    current_user.is_admin?
  end

  def searchable_attributes
    %i[id created_at updated_at user post]
  end
end
