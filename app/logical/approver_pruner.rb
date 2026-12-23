# frozen_string_literal: true

# Demote all approvers who haven't approved at least 30 posts in the last 45
# days. Moderators and recently promoted approvers are exempt. Runs as a monthly
# maintenance task. Approvers who are facing demotion are sent a weekly warning
# dmail first, and are only actually demoted once they've had at least a week's
# notice.
#
# @see config/initializers/good_job.rb
module ApproverPruner
  module_function

  APPROVAL_PERIOD = 45.days
  MINIMUM_APPROVALS = 30

  WARNING_PERIOD = 21.days
  MINIMUM_WARNING_PERIOD = 7.days

  WARNING_TITLE = "You will lose approval privileges soon"

  def enabled?
    Danbooru.config.approver_pruning_enabled?.to_s.truthy?
  end

  # Get the list of inactive approvers.
  # @rbs since: ActiveSupport::TimeWithZone -- count the approvals made in the 45 days after this time
  # @rbs return: Array[User] -- the list of inactive approvers
  def inactive_approvers(since: APPROVAL_PERIOD.ago)
    recently_promoted_approvers = UserFeedback.where(created_at: since..).where_like(:body, "*You have been promoted to an Approver*").pluck(:user_id)

    approvers = User.where(level: User::Levels::APPROVER).where.not(id: recently_promoted_approvers)
    approvers.select do |approver|
      approver.post_approvals.where(created_at: since...(since + APPROVAL_PERIOD)).count < MINIMUM_APPROVALS
    end
  end

  # Get the list of inactive approvers who received a warning dmail at least a
  # week ago (and not so long ago that it's stale).
  # @rbs return: Array[User] -- the list of inactive approvers due for demotion
  def warned_inactive_approvers
    # Count back from the 1st, when approvers were told they'd be demoted, because the job may run late.
    since = Time.zone.now.beginning_of_month - APPROVAL_PERIOD

    inactive_approvers(since: since).select do |approver|
      approver.dmails.received.exists?(title: WARNING_TITLE, created_at: WARNING_PERIOD.ago..MINIMUM_WARNING_PERIOD.ago)
    end
  end

  # Demote all inactive approvers who have already received a warning dmail
  def prune!
    return unless enabled?

    warned_inactive_approvers.each do |user|
      CurrentUser.scoped(User.system) do
        user.update!(level: User::Levels::CONTRIBUTOR)
        user.feedback.create!(category: "neutral", body: "Lost approval privileges", creator: User.system, disable_dmail_notification: true)

        Dmail.create_automated(
          to_id: user.id,
          title: "Approver inactivity",
          body: "You've approved fewer than #{MINIMUM_APPROVALS} posts in the past #{APPROVAL_PERIOD.inspect}. In order to make sure the list of active approvers is up-to-date, you have lost your approval privileges. If you wish to dispute this, you can message an admin to have your permission reinstated.",
        )
      end
    end
  end

  # Send a warning dmail to approvers who are pending demotion.
  def dmail_inactive_approvers!
    return unless enabled?
    return unless Time.zone.today >= Time.zone.today.next_month.beginning_of_month - WARNING_PERIOD

    days_until_next_month = (Time.zone.today.next_month.beginning_of_month - Time.zone.today).to_i

    inactive_approvers.each do |user|
      # Don't send the warning again if the job runs twice, like when it's retried.
      next if user.dmails.received.exists?(from: User.system, title: WARNING_TITLE, created_at: 1.day.ago..)

      Dmail.create_automated(
        to: user,
        title: WARNING_TITLE,
        body: <<~BODY)
          You've approved fewer than #{MINIMUM_APPROVALS} posts in the past #{APPROVAL_PERIOD.inspect}.

          You will lose your approval privileges in #{days_until_next_month} #{"day".pluralize(days_until_next_month)} unless you have approved at least #{MINIMUM_APPROVALS} posts by the end of the month.
        BODY
    end
  end
end
