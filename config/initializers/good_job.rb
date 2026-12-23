GoodJob.active_record_parent_class = "ApplicationRecord"
GoodJob.retry_on_unhandled_error = false
GoodJob.preserve_job_records = true
Rails.application.config.good_job.smaller_number_is_higher_priority = true
Rails.application.config.good_job.dequeue_query_sort = :scheduled_at

# Periodic maintenance jobs, queued by the job workers (`bin/good_job`). Every worker runs the schedule, and GoodJob
# queues each run only once. They can be run by hand or disabled on the Cron page of the /good_job dashboard. Missed runs,
# including runs held while a job was disabled, are queued by QueueMissedCronJobsJob.
time_zone = ActiveSupport::TimeZone[Rails.configuration.time_zone].tzinfo.name
hourly = "0 * * * * #{time_zone}"
daily = "0 0 * * * #{time_zone}"
weekly = "0 0 * * 0 #{time_zone}"
monthly = "0 0 1 * * #{time_zone}"

Rails.application.config.good_job.enable_cron = true
Rails.application.config.good_job.cron = {
  prune_posts: { cron: hourly, class: "PrunePostsJob" },
  prune_rate_limits: { cron: hourly, class: "PruneRateLimitsJob" },
  regenerate_post_counts: { cron: hourly, class: "RegeneratePostCountsJob" },
  prune_uploads: { cron: hourly, class: "PruneUploadsJob" },
  prune_jobs: { cron: hourly, class: "PruneJobsJob" },
  prune_bans: { cron: hourly, class: "PruneBansJob" },

  prune_post_disapprovals: { cron: daily, class: "PrunePostDisapprovalsJob" },
  prune_bulk_update_requests: { cron: daily, class: "PruneBulkUpdateRequestsJob" },
  prune_dmca_requests: { cron: daily, class: "PruneDmcaRequestsJob" },
  bigquery_export_all: { cron: daily, class: "BigqueryExportAllJob" },

  retire_tag_relationships: { cron: weekly, class: "RetireTagRelationshipsJob" },
  dmail_inactive_approvers: { cron: weekly, class: "DmailInactiveApproversJob" },

  prune_approvers: { cron: monthly, class: "PruneApproversJob" },

  queue_missed_cron_jobs: { cron: "*/3 * * * *", class: "QueueMissedCronJobsJob" },
}

# Called when a background job raises an unhandled exception. Only called for background jobs run with `perform_later`,
# not foreground jobs run with `perform_now`.
GoodJob.on_thread_error = lambda do |exception|
  DanbooruLogger.log(exception)
end

# Start the metrics server on http://0.0.0.0:9090/metrics when bin/good_job is run.
if GoodJob::CLI.within_exe?
  Rails.application.config.after_initialize do
    RackMetricsServer.new.start
  end
end

ActiveSupport.on_load(:good_job_application_controller) do
  # Here we are inside GoodJob::ApplicationController. This doesn't inherit from our own ApplicationController, so
  # we need to include our own authentication and exception handling methods.

  include ApplicationController::AuthenticationMethods
  include ApplicationController::ExceptionHandlingMethods
  include Pundit::Authorization

  # Needed to render the default layout for error pages.
  helper ApplicationHelper
  helper IconHelper
  helper UsersHelper

  before_action :set_current_user
  before_action :authorize_user
  before_action :requires_reauthentication
  rescue_from Exception, with: :rescue_exception

  def authorize_user
    authorize(self, :can_view_good_job_dashboard?, policy_class: BackgroundJobPolicy)
  end

  def current_user
    CurrentUser.user
  end
end
