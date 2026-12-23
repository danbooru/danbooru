# frozen_string_literal: true

class WikiPageVersion < ApplicationRecord
  array_attribute :other_names
  dtext_attribute :body, media_embeds: true # defines :dtext_body
  has_dtext_links :body

  belongs_to :wiki_page
  belongs_to_updater
  belongs_to :tag, primary_key: :name, foreign_key: :title, optional: true

  module SearchMethods
    def search(params, current_user)
      q = search_attributes(params, current_user: current_user)

      q.apply_default_order(params)
    end
  end

  extend SearchMethods

  def pretty_title
    title.tr("_", " ")
  end

  def next
    @next ||= wiki_page.versions.where("id > ?", id).first
  end

  def previous
    @previous ||= wiki_page.versions.where(id: ...id).last
  end

  def current
    @current ||= wiki_page.versions.last
  end

  def self.status_fields
    {
      body: "Body",
      other_names_edited?: "OtherNames",
      title: "Renamed",
      was_deleted?: "Deleted",
      was_undeleted?: "Undeleted",
      was_locked?: "Locked",
      was_unlocked?: "Unlocked",
    }
  end

  def other_names_edited?
    previous.present? && other_names != previous.other_names
  end

  def was_deleted?
    previous.present? && is_deleted && !previous.is_deleted
  end

  def was_undeleted?
    previous.present? && !is_deleted && previous.is_deleted
  end

  def was_locked?
    previous.present? && is_locked && !previous.is_locked
  end

  def was_unlocked?
    previous.present? && !is_locked && previous.is_locked
  end

  def self.available_includes
    [:updater, :wiki_page, :tag]
  end
end
