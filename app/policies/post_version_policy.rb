# frozen_string_literal: true

class PostVersionPolicy < ApplicationPolicy
  alias_method :post_version, :record

  def undo?
    unbanned? && post_version.version > 1 && post_version.post.present? && policy(post_version.post).visible?
  end

  def can_mass_undo?
    current_user.is_builder?
  end

  def searchable_attributes
    %i[id updated_at updater_id post_id tags added_tags removed_tags rating rating_changed parent_id parent_changed source source_changed version]
  end

  def api_attributes
    super + [:obsolete_added_tags, :obsolete_removed_tags, :unchanged_tags]
  end
end
