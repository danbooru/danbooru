# frozen_string_literal: true

class TagAliasPolicy < TagRelationshipPolicy
  def destroy?
    current_user.is_admin?
  end
end
