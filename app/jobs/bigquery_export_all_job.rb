# frozen_string_literal: true

# A job that runs daily to export all tables to BigQuery. Spawned by the cron schedule in
# config/initializers/good_job.rb.
class BigqueryExportAllJob < ApplicationJob
  def perform
    BigqueryExportService.async_export_all!
  end
end
