# frozen_string_literal: true

class NewsUpdate < ApplicationRecord
  DURATIONS = [1.day, 2.days, 3.days, 7.days, 14.days]

  attribute :duration, default: -> { 14.days }

  belongs_to :creator, class_name: "User"
  belongs_to :updater, class_name: "User", default: -> { creator }
  has_many :mod_actions, as: :subject, dependent: :destroy

  deletable
  dtext_attribute :message, inline: true

  scope :active, -> { undeleted.where("created_at + duration >= ?", Time.zone.now) }

  validates :duration, inclusion: { in: DURATIONS, message: "is not a valid duration" }, if: :duration_changed?
  validates :message, presence: true, length: { maximum: 280 }, if: -> { new_record? || message_changed? }
  validates :is_deleted, inclusion: { in: [true, false] }, if: :is_deleted_changed?
  validate :validate_active, if: :duration

  after_save :create_mod_action

  def self.search(params, current_user)
    q = search_attributes(params, current_user: current_user)
    q.apply_default_order(params)
  end

  def validate_active
    return if is_deleted? || (persisted? && expired?)

    errors.add(:base, "Can't have more than one active news update at a time") if NewsUpdate.active.excluding(self).exists?
  end

  def create_mod_action
    if previously_new_record?
      ModAction.log("created news update ##{id}", :news_update_create, subject: self, user: updater)
    elsif is_deleted? == true && is_deleted_before_last_save == false
      ModAction.log("deleted news update ##{id}", :news_update_delete, subject: self, user: updater)
    elsif is_deleted? == false && is_deleted_before_last_save == true
      ModAction.log("undeleted news update ##{id}", :news_update_undelete, subject: self, user: updater)
    elsif saved_change_to_message? || saved_change_to_duration?
      ModAction.log("updated news update ##{id}", :news_update_update, subject: self, user: updater)
    end
  end

  def status
    flags = [] #: Array[String]

    flags << "Expired" if expired?
    flags << "Deleted" if is_deleted

    flags << "Active" if flags.empty?

    flags.join(", ")
  end

  def expired?
    expired_at < Time.zone.now
  end

  def expired_at
    created_at + duration
  end
end
