# frozen_string_literal: true

class BackgroundJobPolicy < ApplicationPolicy
  def index?
    true
  end

  def update?
    user.is_admin?
  end

  # Deleting a cron job only discards it, which can't be done once it's running or finished.
  def destroy?
    update? && (record.cron_key.nil? || (!record.finished? && !record.running?))
  end

  def can_see_params?
    user.is_admin?
  end

  # Whether the user can view the /good_job page.
  def can_view_good_job_dashboard?
    user.is_superadmin?
  end

  alias_method :cancel?, :update?
  alias_method :retry?, :update?
  alias_method :run?, :update?

  def visible_for_search(jobs, attribute)
    case attribute
    in :serialized_params | :error unless can_see_params?
      jobs.none
    else
      jobs
    end
  end

  def searchable_attributes
    %i[id created_at updated_at queue_name priority serialized_params scheduled_at performed_at finished_at error active_job_id concurrency_key cron_key cron_at executions_count job_class labels locked_at]
  end

  def api_attributes
    attributes = super
    attributes -= [:serialized_params, :error] unless can_see_params?
    attributes + [:runtime_latency, :queue_latency]
  end
end
