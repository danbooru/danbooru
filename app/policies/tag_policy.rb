# frozen_string_literal: true

class TagPolicy < ApplicationPolicy
  alias_method :tag, :record

  def can_change_category?
    return false if tag.artist.present? && tag.category == Tag.categories.artist
    return true if current_user.is_admin?
    return true if current_user.is_builder? && tag.is_small_tag?
    tag.post_count < 50
  end

  def can_change_deprecated_status?
    return false if (tag.wiki_page.blank? || tag.wiki_page.is_deleted?) && !tag.is_deprecated?

    current_user.is_admin?
  end

  def permitted_attributes
    permitted = [] #: Array[Symbol]
    permitted << :category if can_change_category?
    permitted << :is_deprecated if can_change_deprecated_status?
    permitted
  end

  def searchable_attributes
    %i[id created_at updated_at is_deprecated category post_count name wiki_page artist antecedent_alias consequent_aliases antecedent_implications consequent_implications dtext_links]
  end
end
