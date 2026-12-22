# frozen_string_literal: true

class PoolPolicy < ApplicationPolicy
  alias_method :pool, :record

  def gallery?
    index?
  end

  def update?
    unbanned? && (!pool.is_deleted? || current_user.is_builder?)
  end

  def destroy?
    unbanned? && !pool.is_deleted? && current_user.is_builder?
  end

  def undelete?
    unbanned? && pool.is_deleted? && current_user.is_builder?
  end

  def revert?
    update?
  end

  def rate_limit_for_write(**_options)
    if current_user.is_moderator?
      { action: "pools:write", rate: 8.0 / 1.minute, burst: 120 } # 480 per hour, 600 in first hour
    elsif current_user.is_builder?
      { action: "pools:write", rate: 4.0 / 1.minute, burst: 60 } # 240 per hour, 300 in first hour
    elsif current_user.pool_versions.exists?(created_at: ..24.hours.ago)
      { action: "pools:write", rate: 2.0 / 1.minute, burst: 30 } # 120 per hour, 150 in first hour
    else
      { action: "pools:write", rate: 1.0 / 1.5.minutes, burst: 10 } # 40 per hour, 50 in first hour
    end
  end

  def permitted_attributes
    [:name, :description, :category, :post_ids, :post_ids_string, { post_ids: [] }]
  end

  def searchable_attributes
    %i[id created_at updated_at is_deleted name description post_ids dtext_links]
  end

  def api_attributes
    super + [:post_count]
  end
end
