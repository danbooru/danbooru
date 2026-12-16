# frozen_string_literal: true

class DmcaRequestPolicy < ApplicationPolicy
  def index?
    user.is_superadmin?
  end

  def create?
    true
  end

  def template?
    true
  end

  def update?
    user.is_superadmin?
  end

  def rate_limit_for_create(**_options)
    { rate: 1.0 / 15.minutes, burst: 3 }
  end

  def permitted_attributes_for_create
    [:submitter_name, :submitter_email, :address, :infringing_urls, :original_urls, :proof, :signature]
  end

  def permitted_attributes_for_update
    [:status]
  end

  def visible(relation)
    if user.is_superadmin?
      relation
    else
      relation.none
    end
  end

  def searchable_attributes
    [:id, :created_at, :updated_at, :status, :original_urls, :danbooru_urls, :post_ids, { submitter_name: :exact, submitter_email: :exact, public_id: :exact }]
  end
end
