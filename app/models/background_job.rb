# frozen_string_literal: true

# A BackgroundJob is a job in the good_jobs table. This class is simply an
# extension of GoodJob::Job, with a few extra methods for searching jobs.
#
# @see https://github.com/bensheldon/good_job
class BackgroundJob < GoodJob::Job
  # Delete jobs that finished or were discarded more than 3 days ago. Unfinished jobs are kept.
  def self.prune! #: void
    GoodJob.cleanup_preserved_jobs(older_than: 3.days)
  end

  concerning :SearchMethods do
    class_methods do
      def default_order
        order(created_at: :desc)
      end

      def status_matches(status)
        case status.downcase
        when "queued"
          queued
        when "running"
          running
        when "finished"
          finished
        when "discarded"
          discarded
        else
          all
        end
      end

      def name_matches(name)
        class_name = name.tr(" ", "_").gsub("/", "::").camelize + "Job"
        where_json_contains(:serialized_params, { job_class: class_name })
      end

      def search(params, current_user)
        q = search_attributes(params, current_user: current_user)
        parsed = parse_search_params!(params, name: :string, status: :string)

        if parsed[:name]
          q = q.name_matches(parsed[:name])
        end

        if parsed[:status]
          q = q.status_matches(parsed[:status])
        end

        case params[:order]
        when "created_at"
          q.order(created_at: :desc)
        when "updated_at"
          q.order(updated_at: :desc)
        when "scheduled_at"
          q.order(scheduled_at: :desc)
        when "performed_at"
          q.order(performed_at: :desc)
        when "finished_at"
          q.order(finished_at: :desc)
        else
          q.apply_default_order(params)
        end
      end
    end

    def pretty_name
      job_class.to_s.titleize.delete_suffix(" Job")
    end
  end
end
