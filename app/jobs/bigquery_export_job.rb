# frozen_string_literal: true

# A job that exports a database table to Google Cloud Storage and to Google
# BigQuery. Spawned daily by {BigqueryExportAllJob}.
#
# @see BigqueryExportService
class BigqueryExportJob < ApplicationJob
  include GoodJob::ActiveJobExtensions::Concurrency

  # Don't queue the same table again while it's waiting to be exported or being exported.
  good_job_concurrency_rule label: -> { "bigquery_export:#{arguments.first[:model]}" }, apply_label: true, total_limit: 1

  def job_timeout
    12.hours
  end

  def perform(model:, **options)
    BigqueryExportService.new(model, **options).export!
  end
end
