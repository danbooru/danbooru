# frozen_string_literal: true

class AITagPolicy < ApplicationPolicy
  alias_method :ai_tag, :record

  def index?
    true
  end

  def tag?
    unbanned? && ai_tag.post.present? && policy(ai_tag.post).update?
  end

  def searchable_attributes
    %i[media_asset tag post score]
  end
end
