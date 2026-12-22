# frozen_string_literal: true

class NotePolicy < ApplicationPolicy
  alias_method :note, :record

  def create?
    unbanned? && !note.post&.banblocked?(current_user)
  end

  def update?
    create?
  end

  def preview?
    create?
  end

  def revert?
    update?
  end

  def rate_limit_for_preview(**_options)
    { rate: 2.0 / 1.second, burst: 60 }
  end

  def rate_limit_for_write(**_options)
    if note.invalid?
      { action: "notes:write:invalid", rate: 5.0 / 1.second, burst: 5 }
    elsif current_user.note_versions.exists?(note: note, created_at: 1.hour.ago..)
      { action: "notes:write:note-#{note.id}", rate: 12.0 / 1.minute, burst: 80 } # 720 note edits per hour, 800 in first hour
    elsif current_user.note_versions.exists?(post: note.post, created_at: 1.hour.ago..) && current_user.is_builder?
      { action: "notes:write:post-#{note.post.id}", rate: 12.0 / 1.minute, burst: 80 } # 720 notes per post per hour, 800 in first hour
    elsif current_user.note_versions.exists?(post: note.post, created_at: 1.hour.ago..) && current_user.note_versions.exists?(created_at: ..24.hours.ago)
      { action: "notes:write:post-#{note.post.id}", rate: 4.0 / 1.minute, burst: 60 } # 240 notes per post per hour, 300 in first hour
    elsif current_user.note_versions.exists?(post: note.post, created_at: 1.hour.ago..)
      { action: "notes:write:post-#{note.post.id}", rate: 1.0 / 1.minute, burst: 30 } # 60 notes per post per hour, 90 in first hour
    elsif current_user.is_builder?
      { action: "notes:write", rate: 12.0 / 1.minute, burst: 60 } # 720 posts per hour, 800 in first hour
    elsif current_user.note_versions.exists?(created_at: ..24.hours.ago)
      { action: "notes:write", rate: 2.0 / 1.minute, burst: 30 } # 120 posts per hour, 150 in first hour
    else
      { action: "notes:write", rate: 1.0 / 1.5.minutes, burst: 10 } # 40 posts per hour, 50 in first hour
    end
  end

  def permitted_attributes_for_create
    [:x, :y, :width, :height, :body, :post_id, :html_id]
  end

  def permitted_attributes_for_preview
    permitted_attributes_for_create
  end

  def permitted_attributes_for_update
    [:x, :y, :width, :height, :body, :is_active]
  end

  def searchable_attributes
    %i[id created_at updated_at is_active x y width height body version post]
  end
end
