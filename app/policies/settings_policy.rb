# frozen_string_literal: true

# The policy for a user's settings page. The record is the user whose settings are being viewed or changed.
class SettingsPolicy < ApplicationPolicy
  def show?
    record.id == user.id || user.is_superadmin?
  end

  def update?
    record.id == user.id && !user.is_anonymous?
  end
end
