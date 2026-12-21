# frozen_string_literal: true

class FavoritePolicy < ApplicationPolicy
  alias_method :favorite, :record

  def create?
    unbanned? && current_user.is_member? && (!favorite.is_a?(Favorite) || favorite.post.visible?(current_user))
  end

  def destroy?
    favorite.user_id == current_user.id
  end

  def can_see_favoriter?
    current_user.is_admin? || favorite.user == current_user || !favorite.user.enable_private_favorites?
  end

  def rate_limit_for_write(**_options)
    if current_user.post_votes.exists?(created_at: ..24.hours.ago)
      { action: "favorites:write", rate: 60.0 / 1.minute, burst: 20 } # 3600 per hour, 3620 in first hour
    else
      { action: "favorites:write", rate: 8.0 / 1.minute, burst: 10 } # 480 per hour, 490 in first hour
    end
  end

  def visible(relation)
    if current_user.is_admin?
      relation
    elsif current_user.is_anonymous?
      relation.public_favorites
    else
      relation.where(user: current_user).or(relation.public_favorites)
    end
  end

  def searchable_attributes
    %i[id post user]
  end
end
