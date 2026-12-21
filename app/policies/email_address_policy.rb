# frozen_string_literal: true

class EmailAddressPolicy < ApplicationPolicy
  alias_method :email_address, :record

  def index?
    current_user.is_moderator?
  end

  def show?
    if email_address.user_id == current_user.id
      true
    elsif current_user.is_moderator?
      email_address.user.level < current_user.level
    else
      false
    end
  end

  def edit?
    if email_address.user_id == current_user.id
      !current_user.is_banned?
    else
      policy(email_address.user).can_recover_account?
    end
  end

  def update?
    if email_address.user_id == current_user.id
      !current_user.is_banned? && !current_user.recently_verified_account?
    else
      policy(email_address.user).can_recover_account?
    end
  end

  def destroy?
    email_address.user_id == current_user.id && !current_user.recently_verified_account?
  end

  def verify?
    email_address.user_id == current_user.id
  end

  def send_confirmation?
    # The record is a user here, not an email address.
    user = record
    user.id == current_user.id && user.email_address.present?
  end

  def rate_limit_for_send_confirmation(**_options)
    { rate: 1.0 / 10.minutes, burst: 3 }
  end

  def rate_limit_for_update(**_options)
    if email_address.invalid?
      { action: "email_addresses:write:invalid", rate: 1.0 / 1.second, burst: 5 }
    elsif policy(email_address.user).can_recover_account?
      # sometimes we have to remove an email from an old account to associate it to a new one,
      # so we need a slightly higher rate
      { rate: 2.0 / 10.minutes, burst: 5 }
    else
      { rate: 1.0 / 10.minutes, burst: 3 }
    end
  end

  def permitted_attributes_for_update
    [:address]
  end

  def visible(relation)
    if current_user.is_moderator?
      relation.where(user: User.where(level: ...current_user.level).or(User.where(id: current_user.id)))
    else
      relation.none
    end
  end

  def searchable_attributes
    %i[id created_at updated_at user address normalized_address is_verified is_deliverable]
  end
end
