# frozen_string_literal: true

class UserUpgradePolicy < ApplicationPolicy
  alias_method :user_upgrade, :record

  def create?
    false
  end

  def new?
    true
  end

  def rate_limit_for_create(**_options)
    { rate: 1.0 / 1.minute, burst: 10 }
  end

  def show?
    user_upgrade.recipient == current_user || user_upgrade.purchaser == current_user
  end

  def refund?
    false
  end

  def receipt?
    user_upgrade.purchaser == current_user && user_upgrade.has_receipt?
  end

  def payment?
    false
  end

  def visible(relation)
    relation.where(recipient: current_user).or(relation.where(purchaser: current_user))
  end

  def searchable_attributes
    %i[id created_at updated_at upgrade_type status transaction_id payment_processor recipient purchaser]
  end
end
