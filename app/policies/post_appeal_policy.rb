# frozen_string_literal: true

class PostAppealPolicy < ApplicationPolicy
  alias_method :post_appeal, :record

  def edit?
    update?
  end

  def update?
    unbanned? && post_appeal.pending? && post_appeal.creator_id == current_user.id
  end

  def permitted_attributes_for_create
    [:post_id, :reason]
  end

  def permitted_attributes_for_update
    [:reason]
  end

  def searchable_attributes
    %i[id created_at updated_at reason status creator post]
  end
end
