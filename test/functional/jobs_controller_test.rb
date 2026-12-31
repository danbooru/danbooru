require "test_helper"

class JobsControllerTest < ActionDispatch::IntegrationTest
  context "The jobs controller" do
    setup do
      @user = create(:admin_user)
      @job = create(:good_job, scheduled_at: 1.minute.ago)
    end

    context "index action" do
      should "list the jobs" do
        get jobs_path

        assert_response :success
        assert_select "td", text: "Prune Bans"
      end

      should "show the Good Jobs link to superadmins only" do
        get_auth jobs_path, create(:superadmin_user)
        assert_select "a[href='#{good_job_path}']", count: 1

        get_auth jobs_path, @user
        assert_select "a[href='#{good_job_path}']", count: 0
      end

      should respond_to_search(status: "running").with { [] }
      should respond_to_search(status: "queued").with { [@job] }
      should respond_to_search(status: "finished").with { [] }
      should respond_to_search(status: "discarded").with { [] }
      should respond_to_search(name: "prune bans").with { @job }
      should respond_to_search(name: "prune posts").with { [] }

      should "filter jobs by status" do
        finished_job = create(:good_job, performed_at: 1.minute.ago, finished_at: 1.minute.ago)
        discarded_job = create(:good_job, performed_at: 1.minute.ago, finished_at: 1.minute.ago, error: "RuntimeError: failed")

        get jobs_path(search: { status: "queued" }), as: :json
        assert_equal([@job.id], response.parsed_body.pluck("id"))

        get jobs_path(search: { status: "finished" }), as: :json
        assert_equal([discarded_job.id, finished_job.id], response.parsed_body.pluck("id"))

        get jobs_path(search: { status: "discarded" }), as: :json
        assert_equal([discarded_job.id], response.parsed_body.pluck("id"))
      end

      should "find each type of job by its name in the search form" do
        ApplicationJob.job_classes.without(PruneBansJob).each { |job_class| create(:good_job, job: job_class.new) }

        get jobs_path
        names = css_select("select[name='search[name]'] option").pluck("value").compact_blank
        assert_equal(ApplicationJob.job_classes.size, names.size)

        names.each do |name|
          get jobs_path(search: { name: name })
          assert_equal([name], css_select("td.name-column").map { |td| td.text.strip })
        end
      end

      should "order jobs by date" do
        other_job = create(:good_job, created_at: 1.day.ago, updated_at: 1.day.from_now, scheduled_at: 1.day.from_now, performed_at: 1.hour.ago, finished_at: 1.hour.ago)
        @job.update!(performed_at: 1.day.ago, finished_at: 1.minute.ago)

        get jobs_path(search: { order: "created_at" }), as: :json
        assert_equal([@job.id, other_job.id], response.parsed_body.pluck("id"))

        get jobs_path(search: { order: "updated_at" }), as: :json
        assert_equal([other_job.id, @job.id], response.parsed_body.pluck("id"))

        get jobs_path(search: { order: "scheduled_at" }), as: :json
        assert_equal([other_job.id, @job.id], response.parsed_body.pluck("id"))

        get jobs_path(search: { order: "performed_at" }), as: :json
        assert_equal([other_job.id, @job.id], response.parsed_body.pluck("id"))

        get jobs_path(search: { order: "finished_at" }), as: :json
        assert_equal([@job.id, other_job.id], response.parsed_body.pluck("id"))
      end

      should "return 422 for name and status params that aren't strings" do
        get jobs_path, params: { search: { name: ["a"] }}, as: :json
        assert_response 422
        assert_equal("name must be a string", response.parsed_body["message"])

        get jobs_path, params: { search: { status: ["queued"] }}, as: :json
        assert_response 422
      end

      context "searching by params" do
        setup do
          @victim = create(:user)
          mail_job = MailDeliveryJob.new("UserMailer", "password_reset", "deliver_now", args: [@victim])
          @user_job = create(:good_job, job: mail_job, serialized_params: mail_job.serialize)
          @search = { serialized_params: { arguments: [{ args: [{ _aj_globalid: @victim.to_global_id.to_s }] }] }}
        end

        should "not allow non-admins to search by params" do
          get jobs_path(search: @search), as: :json

          assert_response :success
          assert_equal([], response.parsed_body)
        end

        should "not allow members to search by params" do
          get_auth jobs_path(search: @search), create(:user), as: :json

          assert_response :success
          assert_equal([], response.parsed_body)
        end

        should "allow admins to search by params" do
          get_auth jobs_path(search: @search), @user, as: :json

          assert_response :success
          assert_equal([@user_job.id], response.parsed_body.pluck("id"))
        end
      end

      context "a job with an error" do
        setup do
          @failed_job = create(:good_job, error: "Net::SMTPFatalError: 550 <victim@example.com> rejected")
        end

        should "not show the error to non-admins" do
          get jobs_path, as: :json

          assert_response :success
          assert_not_includes(response.body, "victim@example.com")
        end

        should "show the error to admins" do
          get_auth jobs_path, @user, as: :json

          assert_response :success
          assert_includes(response.body, "victim@example.com")
        end

        should "not allow non-admins to search by the error" do
          get jobs_path(search: { error_ilike: "*victim@*" }), as: :json

          assert_response :success
          assert_equal([], response.parsed_body)
        end

        should "allow admins to search by the error" do
          get_auth jobs_path(search: { error_ilike: "*victim@*" }), @user, as: :json

          assert_response :success
          assert_equal([@failed_job.id], response.parsed_body.pluck("id"))
        end
      end
    end

    context "cancel action" do
      should "discard the job" do
        put_auth cancel_job_path(@job), @user, xhr: true

        assert_response :success
        assert_equal(:discarded, @job.reload.status)
        assert_match(/Canceled/, @job.error)
      end

      should "not allow moderators to cancel jobs" do
        put_auth cancel_job_path(@job), create(:moderator_user), xhr: true

        assert_response 403
        assert_nil(@job.reload.finished_at)
      end
    end

    context "retry action" do
      should "put the job back in the queue" do
        @job.discard_job("Canceled")
        @job.active_job.class.stubs(:queue_adapter).returns(GoodJob::Adapter.new)
        put_auth retry_job_path(@job), @user, xhr: true

        assert_response :success
        assert_nil(@job.reload.finished_at)
      end

      should "not allow moderators to retry jobs" do
        @job.discard_job("Canceled")
        put_auth retry_job_path(@job), create(:moderator_user), xhr: true

        assert_response 403
        assert_not_nil(@job.reload.finished_at)
      end
    end

    context "run action" do
      should "schedule the job to run now" do
        @job.update!(scheduled_at: 1.day.from_now)
        put_auth run_job_path(@job), @user, xhr: true

        assert_response :success
        assert_in_delta(Time.zone.now, @job.reload.scheduled_at, 1.minute)
      end

      should "not allow moderators to run jobs" do
        assert_no_changes(-> { @job.reload.scheduled_at }) do
          put_auth run_job_path(@job), create(:moderator_user), xhr: true
          assert_response 403
        end
      end
    end

    context "destroy action" do
      should "delete the job" do
        delete_auth job_path(@job), @user, xhr: true
        assert_response :success
        assert_equal(false, GoodJob::Job.exists?(@job.id))
      end

      should "not allow moderators to destroy jobs" do
        delete_auth job_path(@job), create(:moderator_user), xhr: true

        assert_response 403
        assert_equal(true, GoodJob::Job.exists?(@job.id))
      end
    end
  end
end
