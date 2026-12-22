# frozen_string_literal: true

class FavoriteGroupPolicy < ApplicationPolicy
  alias_method :favorite_group, :record

  def show?
    current_user.is_superadmin? || favorite_group.creator_id == current_user.id || favorite_group.is_public
  end

  def create?
    unbanned?
  end

  def update?
    unbanned? && favorite_group.creator_id == current_user.id
  end

  def add_post?
    update?
  end

  def remove_post?
    update?
  end

  def can_enable_privacy?
    favorite_group.creator.is_gold?
  end

  def rate_limit_for_create(**_options)
    if favorite_group.invalid?
      { action: "favorite_group:create:invalid", rate: 1.0 / 1.second, burst: 10 }
    else
      { action: "favorite_group:create", rate: 1.0 / 1.minute, burst: 10 } # 60 per hour, 70 in first hour
    end
  end

  def permitted_attributes
    [:name, :post_ids_string, :is_public, :is_private, :post_ids, { post_ids: [] }]
  end

  def visible(relation)
    if current_user.is_superadmin?
      relation
    elsif current_user.is_anonymous?
      relation.is_public
    else
      relation.is_public.or(relation.where(creator: current_user))
    end
  end

  def searchable_attributes
    %i[id created_at updated_at name is_public post_ids creator]
  end
end
