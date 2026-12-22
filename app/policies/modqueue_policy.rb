# frozen_string_literal: true

class ModqueuePolicy < ApplicationPolicy
  def index?
    current_user.is_approver?
  end
end
