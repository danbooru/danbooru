# frozen_string_literal: true

class ArtistVersion < ApplicationRecord
  array_attribute :urls
  array_attribute :other_names

  belongs_to_updater
  belongs_to :artist

  module SearchMethods
    def search(params, current_user)
      q = search_attributes(params, current_user: current_user)

      case params[:order]
      when /\A(id|created_at|updated_at|name)(?:_(asc|desc))?\z/
        dir = $2 || :desc
        q = q.order($1 => dir).order(id: :desc)
      else
        q = q.apply_default_order(params)
      end

      q
    end
  end

  extend SearchMethods

  def previous
    @previous ||= ArtistVersion.where("artist_id = ? and created_at < ?", artist_id, created_at).order(created_at: :desc).limit(1).to_a
    @previous.first
  end

  def self.status_fields
    {
      name: "Renamed",
      urls_changed?: "URLs",
      other_names_changed?: "OtherNames",
      group_name: "GroupName",
      was_deleted?: "Deleted",
      was_undeleted?: "Undeleted",
      was_banned?: "Banned",
      was_unbanned?: "Unbanned",
    }
  end

  def other_names_changed?
    other_names != previous.other_names
  end

  def urls_changed?
    ((urls - previous.urls) | (previous.urls - urls)).length.positive?
  end

  def was_deleted?
    is_deleted && !previous.is_deleted
  end

  def was_undeleted?
    !is_deleted && previous.is_deleted
  end

  def was_banned?
    is_banned && !previous.is_banned
  end

  def was_unbanned?
    !is_banned && previous.is_banned
  end

  def self.available_includes
    [:updater, :artist]
  end
end
