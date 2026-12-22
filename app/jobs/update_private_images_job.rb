# frozen_string_literal: true

# A job that runs every half hour to update which images are private on the image server. Spawned by
# {DanbooruMaintenance}.
#
# @see {PrivateImageMarker}
class UpdatePrivateImagesJob < ApplicationJob
  include GoodJob::ActiveJobExtensions::Concurrency

  queue_with_priority 10

  good_job_concurrency_rule label: "update_private_images", apply_label: true, total_limit: 1

  def job_timeout
    2.hours
  end

  # If a run fails, the next one starts from the last run that succeeded, so it covers the same images again.
  def perform
    last_run = BackgroundJob.where(job_class: self.class.name).succeeded.maximum(:performed_at)

    # Finished jobs are deleted after 3 days, so go back that far if there's no earlier run.
    last_run ||= 3.days.ago

    # Include a few extra minutes, in case a change made before the last run was committed after it.
    PrivateImageMarker.update_changed!(since: last_run - 5.minutes)
  end
end
