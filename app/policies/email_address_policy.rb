# frozen_string_literal: true

class EmailAddressPolicy < ApplicationPolicy
  def index?
    user.is_superadmin?
  end

  def show?
    if record.user_id == user.id
      true
    elsif user.is_moderator?
      record.user.level < user.level
    else
      false
    end
  end

  def edit?
    if record.user_id == user.id
      !user.is_banned?
    else
      policy(record.user).can_recover_account?
    end
  end

  def update?
    if record.user_id == user.id
      !user.is_banned? && !user.recently_verified_account?
    else
      policy(record.user).can_recover_account?
    end
  end

  def destroy?
    record.user_id == user.id && !user.recently_verified_account?
  end

  def verify?
    record.user_id == user.id
  end

  def send_confirmation?
    # XXX record is a user, not the email address.
    record.id == user.id && record.email_address.present?
  end

  def rate_limit_for_index(**_options)
    { rate: 1.0 / 10.seconds, burst: 10 }
  end

  def rate_limit_for_show(**_options)
    if record.user_id == user.id
      {}
    else
      { rate: 1.0 / 10.seconds, burst: 10 }
    end
  end

  # The edit page shows the user's current email.
  alias_method :rate_limit_for_edit, :rate_limit_for_show

  def rate_limit_for_send_confirmation(**_options)
    { rate: 1.0 / 10.minutes, burst: 3 }
  end

  def rate_limit_for_update(**_options)
    # Only malformed addresses get the higher limit. Addresses that are already taken get the normal one.
    if record.invalid? && record.errors.of_kind?(:address, :invalid)
      { action: "email_addresses:write:invalid", rate: 1.0 / 1.second, burst: 5 }
    elsif policy(record.user).can_recover_account?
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
    if user.is_superadmin?
      relation.where(user: User.where(level: ...user.level).or(User.where(id: user.id)))
    else
      relation.none
    end
  end

  def searchable_attributes
    %i[id created_at updated_at user address normalized_address is_verified is_deliverable]
  end
end
