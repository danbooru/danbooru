require "test_helper"

class BigqueryExportJobTest < ActiveJob::TestCase
  context "BigqueryExportJob" do
    setup do
      BigqueryExportJob.stubs(:queue_adapter).returns(GoodJob::Adapter.new(execution_mode: :external))
    end

    should "not queue the same table more than once at a time" do
      BigqueryExportJob.perform_later(model: Artist)
      BigqueryExportJob.perform_later(model: Artist)
      BigqueryExportJob.perform_later(model: Tag)

      assert_equal([Artist, Tag], GoodJob::Job.where(job_class: "BigqueryExportJob").map { it.active_job.arguments.first[:model] }.sort_by(&:name))
    end
  end
end
