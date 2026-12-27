# frozen_string_literal: true

class ForumTopic < ApplicationRecord
  alias_attribute :category, :category_id

  enum :category, {
    "General": 0,
    "Tags": 1,
    "Bugs & Features": 2,
    "Q&A": 3,
    "Contests": 4,
  }, scopes: false, instance_methods: false, validate: true, default: "General"

  enum :min_level, {
    None: 0,
    **User.level_hash,
  }, scopes: false, instance_methods: false, validate: true, default: "None"

  belongs_to :creator, class_name: "User"
  belongs_to :updater, class_name: "User", default: -> { creator }
  has_many :forum_posts, foreign_key: "topic_id", dependent: :destroy, inverse_of: :topic
  has_many :forum_topic_visits
  has_one :forum_topic_visit_by_current_user, -> { where(user_id: CurrentUser.id) }, class_name: "ForumTopicVisit"
  # DISTINCT ON makes preloading only load the first post of each topic, instead of every post.
  has_one :original_post, -> { select("DISTINCT ON (forum_posts.topic_id) forum_posts.*").order(:topic_id, :id) }, class_name: "ForumPost", foreign_key: "topic_id", inverse_of: :topic
  has_many :incoming_dtext_links, -> { forum_post.forum_topic_link }, class_name: "DtextLink", foreign_key: :link_target, primary_key: :id
  has_many :linking_forum_posts, -> { distinct }, through: :incoming_dtext_links, source: :model, source_type: "ForumPost"
  has_many :bulk_update_requests
  has_many :tag_aliases
  has_many :tag_implications
  has_many :mod_actions, as: :subject, dependent: :destroy

  normalizes :category, with: ->(category) { category.to_s.titleize.presence }
  normalizes :min_level, with: ->(min_level) { min_level.to_s.capitalize.presence }

  validates :title, visible_string: true, length: { maximum: 200 }, if: -> { new_record? || title_changed? }
  validates :is_sticky, inclusion: { in: [true, false] }, if: :is_sticky_changed?
  validates :is_locked, inclusion: { in: [true, false] }, if: :is_locked_changed?

  accepts_nested_attributes_for :original_post

  before_update :create_mod_action
  after_update :update_posts_on_deletion_or_undeletion
  after_update :update_original_post
  after_save(if: ->(topic) { topic.is_locked? && topic.saved_change_to_is_locked? }) do
    ModAction.log("locked forum topic ##{id}", :forum_topic_lock, subject: self, user: updater)
  end

  deletable

  scope :public_only, -> { where(min_level: "None") }
  scope :private_only, -> { where.not(min_level: "None") }
  scope :pending, -> { where(id: BulkUpdateRequest.has_topic.pending.select(:forum_topic_id)) }
  scope :approved, -> { where(category_id: 1).where(id: BulkUpdateRequest.approved.has_topic.select(:forum_topic_id)).where.not(id: BulkUpdateRequest.has_topic.pending.or(BulkUpdateRequest.has_topic.rejected).select(:forum_topic_id)) }
  scope :rejected, -> { where(category_id: 1).where(id: BulkUpdateRequest.rejected.has_topic.select(:forum_topic_id)).where.not(id: BulkUpdateRequest.has_topic.pending.or(BulkUpdateRequest.has_topic.approved).select(:forum_topic_id)) }

  module SearchMethods
    def read_by_user(user)
      last_forum_read_at = user.last_forum_read_at || Time.zone.parse("2000-01-01")

      ignored_topics = user.forum_topic_visits.ignored.select(:forum_topic_id)
      read_topics = user.visited_forum_topics.merge(ForumTopicVisit.normal).where("forum_topic_visits.last_read_at >= forum_topics.updated_at")
      old_topics = where("? >= forum_topics.updated_at", last_forum_read_at).where.not(id: user.forum_topic_visits.unread.select(:forum_topic_id))

      where(id: ignored_topics).or(where(id: read_topics)).or(where(id: old_topics))
    end

    def unread_by_user(user)
      where.not(id: ForumTopic.read_by_user(user))
    end

    def sticky_first
      order(is_sticky: :desc, updated_at: :desc, id: :desc)
    end

    def default_order
      order(updated_at: :desc, id: :desc)
    end

    def search(params, current_user)
      q = search_attributes(params, current_user: current_user)

      parsed = parse_search_params!(params, is_private: :boolean, is_read: :boolean, is_ignored: :boolean)

      if parsed[:is_private] == true
        q = q.private_only
      elsif parsed[:is_private] == false
        q = q.public_only
      end

      case params[:status]
      when "pending"
        q = q.pending
      when "approved"
        q = q.approved
      when "rejected"
        q = q.rejected
      end

      if parsed[:is_read] == true
        q = q.read_by_user(current_user)
      elsif parsed[:is_read] == false
        q = q.unread_by_user(current_user)
      end

      ignored_topics = current_user.forum_topic_visits.ignored.select(:forum_topic_id)
      if parsed[:is_ignored] == true
        q = q.where(id: ignored_topics)
      elsif parsed[:is_ignored] == false
        q = q.where.not(id: ignored_topics)
      end

      case params[:order]
      when "sticky"
        q = q.sticky_first
      when "id"
        q = q.order(id: :desc)
      else
        q = q.apply_default_order(params)
      end

      q
    end
  end

  module VisitMethods
    def mark_as_read!(user = CurrentUser.user)
      return if user.is_anonymous?

      visit = ForumTopicVisit.find_by(user_id: user.id, forum_topic_id: id)
      visit ||= ForumTopicVisit.create_or_find_by!(user_id: user.id, forum_topic_id: id) { |new_visit| new_visit.last_read_at = updated_at }
      visit.with_lock do
        visit.update!(last_read_at: updated_at, status: (visit.ignored? ? :ignored : :normal))
      end

      unread_topics = ForumTopic.visible(user).active.unread_by_user(user)

      if !unread_topics.exists?
        user.update!(last_forum_read_at: Time.zone.now)
        ForumTopicVisit.prune!(user)
      end
    end
  end

  extend SearchMethods
  include VisitMethods

  def category_id
    self.class.categories[category]
  end

  def min_level_id
    self.class.min_levels[min_level]
  end

  # XXX forum_topic_visit_by_current_user is a hack to reduce queries on the forum index.
  def is_read?
    return true if CurrentUser.is_anonymous?
    return true if new_record?

    return true if forum_topic_visit_by_current_user&.ignored?
    return false if forum_topic_visit_by_current_user&.unread?

    topic_last_read_at = forum_topic_visit_by_current_user&.last_read_at || Time.zone.parse("2000-01-01")
    forum_last_read_at = CurrentUser.last_forum_read_at || Time.zone.parse("2000-01-01")

    (topic_last_read_at >= updated_at) || (forum_last_read_at >= updated_at)
  end

  def is_private?
    min_level != "None"
  end

  def create_mod_action
    if is_deleted && !is_deleted_was
      ModAction.log("deleted forum topic ##{id}", :forum_topic_delete, subject: self, user: updater)
    elsif !is_deleted && is_deleted_was
      ModAction.log("undeleted forum topic ##{id}", :forum_topic_undelete, subject: self, user: updater)
    end
  end

  # The combined status of the topic's bulk update requests, as shown on the forum index.
  #: () -> Symbol?
  def bulk_update_request_status
    if bulk_update_requests.any?(&:is_pending?)
      :pending
    elsif category == "Tags" && bulk_update_requests.present? && bulk_update_requests.all?(&:is_approved?)
      :approved
    elsif category == "Tags" && bulk_update_requests.present? && bulk_update_requests.all?(&:is_rejected?)
      :rejected
    end
  end

  def last_page
    (response_count / Danbooru.config.posts_per_page.to_f).ceil
  end

  # Delete all posts when the topic is deleted. Undelete all posts when the topic is undeleted.
  def update_posts_on_deletion_or_undeletion
    if saved_change_to_is_deleted?
      forum_posts.update!(is_deleted: is_deleted, updater: updater)
    end
  end

  def update_original_post
    original_post&.update_columns(updater_id: updater.id, updated_at: Time.zone.now)
  end

  def self.available_includes
    [:creator, :updater, :original_post]
  end
end
