# frozen_string_literal: true

# A job that exports a database table to Google Cloud Storage and to Google
# BigQuery. Spawned daily by {BigqueryExportAllJob}.
#
# @see BigqueryExportService
class BigqueryExportJob < ApplicationJob
  def job_timeout
    12.hours
  end

  def perform(model:, **options)
    BigqueryExportService.new(model, **options).export!
  end
end
