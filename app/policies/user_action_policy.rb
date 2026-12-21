# frozen_string_literal: true

class UserActionPolicy < ApplicationPolicy
  alias_method :user_action, :record

  def index?
    current_user.is_moderator?
  end

  def can_see_user?
    case user_action.model_type
    when "Comment"
      policy(user_action.model).can_see_creator?
    when "PostFlag"
      policy(user_action.model).can_view_flagger?
    when "PostDisapproval"
      policy(user_action.model).can_view_creator?
    else
      true
    end
  end

  def searchable_attributes
    %i[event_type user model]
  end
end
