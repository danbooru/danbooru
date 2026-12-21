# frozen_string_literal: true

class TagImplicationPolicy < TagRelationshipPolicy
  def destroy?
    current_user.is_admin?
  end
end
