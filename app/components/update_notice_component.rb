# frozen_string_literal: true

# The "Updated by bkub 5 minutes ago" notice below a comment, forum post, or other record that was edited or deleted.
class UpdateNoticeComponent < ApplicationComponent
  attr_reader :record, :current_user, :interval

  # @rbs record: (Comment | ForumPost | UserFeedback | WikiPage)? -- The record that was edited. Nothing is shown if it's nil.
  # @rbs current_user: User -- The current user.
  # @rbs interval: ActiveSupport::Duration -- How long after creating the record its creator can edit it without a notice.
  # @rbs return: void
  def initialize(record:, current_user:, interval: 5.minutes)
    super
    @record = record
    @current_user = current_user
    @interval = interval
  end

  def render? #: bool
    record.present? && (updated_by_other_user? || record.updated_at - record.created_at > interval)
  end

  def action #: String
    if record.try(:is_deleted?)
      "Deleted"
    else
      "Updated"
    end
  end

  # Not every record saves who updated it. Feedbacks, for example, don't.
  def has_updater? #: bool
    record.respond_to?(:updater_id)
  end

  def updated_by_other_user? #: bool
    has_updater? && record.updater_id != record.creator_id
  end

  def hide_updater? #: bool
    updated_by_other_user? && record.updater.is_moderator? && !policy(record).can_see_updater_notice?
  end
end
