# frozen_string_literal: true

class DmcaRequestPolicy < ApplicationPolicy
  alias_method :dmca_request, :record

  def index?
    current_user.is_superadmin?
  end

  def create?
    true
  end

  def template?
    true
  end

  def update?
    current_user.is_superadmin?
  end

  alias_method :ban?, :update?

  def rate_limit_for_create(**_options)
    if dmca_request.invalid?
      { action: "dmca_requests:create:invalid", rate: 1.0 / 1.second, burst: 5 }
    else
      { rate: 3.0 / 5.minutes, burst: 3 }
    end
  end

  def permitted_attributes_for_new
    [:submitter_name, :submitter_email, :address, :infringing_urls, :original_urls, :proof]
  end

  def permitted_attributes_for_create
    [*permitted_attributes_for_new, :signature, :perjury_agree, :good_faith_agree]
  end

  def permitted_attributes_for_update
    [:status]
  end

  def visible(relation)
    if current_user.is_superadmin?
      relation
    else
      relation.none
    end
  end

  def searchable_attributes
    [:id, :created_at, :updated_at, :status, :infringing_urls, :original_urls, :danbooru_urls, :post_ids, { submitter_name: :exact, submitter_email: :exact, public_id: :exact }]
  end
end
