# frozen_string_literal: true

class NoteVersion < ApplicationRecord
  attribute :id, :id

  belongs_to :post
  belongs_to :note
  belongs_to_updater counter_cache: "note_update_count"

  def self.search(params, current_user)
    q = search_attributes(params, current_user: current_user)

    q.apply_default_order(params)
  end

  def previous
    @previous ||= NoteVersion.where("note_id = ? and version < ?", note_id, version).order(updated_at: :desc).limit(1).to_a
    @previous.first
  end

  def self.status_fields
    {
      body: "Body",
      was_moved?: "Moved",
      was_resized?: "Resized",
      was_deleted?: "Deleted",
      was_undeleted?: "Undeleted",
    }
  end

  def was_moved?
    previous.present? && (x != previous.x || y != previous.y)
  end

  def was_resized?
    previous.present? && (width != previous.width || height != previous.height)
  end

  def was_deleted?
    previous.present? && !is_active && previous.is_active
  end

  def was_undeleted?
    previous.present? && is_active && !previous.is_active
  end

  def self.available_includes
    [:updater, :note, :post]
  end
end
