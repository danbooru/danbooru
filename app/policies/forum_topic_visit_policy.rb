# frozen_string_literal: true

class ForumTopicVisitPolicy < ApplicationPolicy
  def update?
    !user.is_anonymous?
  end

  def permitted_attributes_for_update
    [:status]
  end

  def visible(relation)
    if user.is_superadmin?
      relation
    else
      relation.where(user: user)
    end
  end

  def searchable_attributes
    %i[id created_at updated_at user forum_topic last_read_at status]
  end
end
