# frozen_string_literal: true

class UserNameChangeRequest < ApplicationRecord
  attribute :id, :id
  attribute :user_id, :id

  belongs_to :user

  attr_accessor :updater, :is_deletion, :skip_dmail

  validate :not_limited, on: :create
  validate :validate_not_system_user, on: :create
  validates :original_name, presence: true
  validates :desired_name, presence: true, user_name: true, on: :create, unless: :is_deletion

  after_create :update_name!
  after_create :create_mod_action
  after_create :send_dmail

  def self.search(params, current_user)
    q = search_attributes(params, current_user: current_user)
    parsed = parse_search_params!(params, old_name: :string, new_name: :string)

    if parsed[:old_name]
      q = q.where("lower(original_name) = ?", User.normalize_name(parsed[:old_name]))
    end

    if parsed[:new_name]
      q = q.where("lower(desired_name) = ?", User.normalize_name(parsed[:new_name]))
    end

    q.apply_default_order(params)
  end

  def update_name!
    user.update!(name: desired_name)
  end

  def validate_not_system_user
    errors.add(:base, "The system account can't be renamed") if user&.is_system?
  end

  def not_limited
    return if is_deletion
    return if user.name_invalid?
    return if updater && updater != user

    if user.user_name_change_requests.exists?(created_at: (1.week.ago..))
      errors.add(:base, "You can only submit one name change request per week")
    end
  end

  def create_mod_action
    return if updater.nil? || user == updater
    ModAction.log("changed user ##{user.id}'s name from #{original_name} to #{desired_name}", :user_name_change, subject: user, user: updater)
  end

  def send_dmail
    return if skip_dmail || updater.nil? || user == updater
    Dmail.create_automated(to: user, disable_email_notifications: true, title: "Your username has been changed", body: <<~EOS)
      Your username has been changed from #{original_name} to #{desired_name}. Your old name was either no longer valid or it violated site rules. You can change it to something else after one week. Please make sure your name follows the [[help:community rules|community rules]].
    EOS
  end
end
