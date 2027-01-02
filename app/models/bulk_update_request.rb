# frozen_string_literal: true

class BulkUpdateRequest < ApplicationRecord
  extend Memoist

  attribute :id, :id
  attribute :title, :string
  attribute :reason, :string
  attribute :forum_topic_id, :id
  attribute :forum_post_id, :id

  # defines :dtext_reason
  # XXX media embed validations must match forum post validations
  dtext_attribute :reason, media_embeds: { max_embeds: 5, max_tag_request_embeds: DText::MAX_TAG_REQUEST_EMBEDS - 1, max_large_emojis: 5, max_small_emojis: 100, max_video_size: 1.megabyte, sfw_only: true }

  belongs_to :user
  belongs_to :forum_topic, optional: true
  belongs_to :forum_post, optional: true
  belongs_to :approver, optional: true, class_name: "User"

  has_many :votes, through: :forum_post

  delegate :approval_level, to: :processor

  normalizes :script, with: ->(script) { script.to_s.unicode_normalize(:nfc).normalize_whitespace.strip }

  # XXX these validations must match the forum post validations
  validates :reason, visible_string: true, length: { maximum: 20_000 }, dtext: { max_links: ForumPost::MAX_LINKS }, on: :create
  validates :title, visible_string: true, length: { maximum: 200 }, on: :create, if: ->(bur) { bur.forum_topic_id.blank? }

  validates :script, visible_string: true, length: { maximum: 20_000 }, if: -> { new_record? || script_changed? }
  # Check the values given by the user, because IDs that aren't whole numbers are cast to nil.
  validates :forum_topic, presence: { message: "must exist" }, if: ->(bur) { !bur.forum_topic_id_before_type_cast.to_s.strip.empty? }
  validates :forum_post, presence: { message: "must exist" }, if: ->(bur) { !bur.forum_post_id_before_type_cast.to_s.strip.empty? }
  validate :validate_script, if: -> { script.present? && script_changed? }
  validate :validate_approval, on: :approval
  validate :validate_forum_topic, if: :forum_topic_changed?
  validate :validate_forum_post, if: :forum_post_changed?

  before_save :update_tags, if: :script_changed?
  after_create :post_to_forum

  enum :status, {
    pending: "pending",
    approved: "approved",
    rejected: "rejected",
    processing: "processing",
    failed: "failed",
  }, instance_methods: false, default: :pending

  scope :pending_first, -> { order(Arel.sql("(case status when 'processing' then 0 when 'pending' then 1 when 'approved' then 2 when 'rejected' then 3 when 'failed' then 4 else 5 end)")) }
  scope :has_topic, -> { where.not(forum_topic: nil) }

  module SearchMethods
    def search(params, current_user)
      q = search_attributes(params, current_user: current_user)
      parsed = parse_search_params!(params, status: [:enum], can_approve: :boolean, score: :expression)
      can_approve = parsed[:can_approve]

      if parsed[:status]
        q = q.where(status: parsed[:status])
      end

      if !can_approve.nil? && parsed[:status]&.exclude?("pending")
        q = q.none
      elsif !can_approve.nil?
        tags = Tag.where(name: q.pending.select(Arel.sql("unnest(tags)"))).to_a

        ids = q.pending.includes(:forum_topic, forum_post: :topic).select { |bur| Pundit.policy!(current_user, bur).approve?(tags:) == can_approve }.map(&:id)
        q = q.where(id: ids)
      end

      params[:order] ||= "status_desc"

      if parsed[:score] || params[:order].in?(%w[score score_desc score_asc])
        q = q.with_score
      end

      if parsed[:score]
        q = q.where_numeric_matches(arel_table[:score], parsed[:score])
      end

      case params[:order]
      when "id_desc"
        q = q.order(id: :desc)
      when "id_asc"
        q = q.order(id: :asc)
      when "updated_at_desc"
        q = q.order(updated_at: :desc, id: :desc)
      when "updated_at_asc"
        q = q.order(updated_at: :asc, id: :asc)
      when "score", "score_desc"
        q = q.order(score: :desc, id: :desc)
      when "score_asc"
        q = q.order(score: :asc, id: :desc)
      else
        q = q.apply_default_order(params)
      end

      q
    end

    def with_score
      subquery = left_outer_joins(:votes).group(:id).select("bulk_update_requests.*")
      subquery = subquery.select("COALESCE(SUM(forum_post_votes.score), 0) AS score")
      from(subquery.arel.as("bulk_update_requests"))
    end
  end

  module ApprovalMethods
    def forum_updater
      @forum_updater ||= ForumUpdater.new(forum_topic)
    end

    def approve!(approver)
      transaction do
        CurrentUser.scoped(approver) do
          self.approver = approver
          self.status = "processing"

          if save(context: :approval)
            processor.process_later!
            forum_updater.update("The #{bulk_update_request_link} (forum ##{forum_post.id}) has been approved by @#{approver.name}.") if forum_post.present?
          end
        end
      end
    end

    def post_to_forum
      body = "[bur:#{id}]\n\n#{reason}"

      self.forum_topic = ForumTopic.new(title: title, category: "Tags", creator: user) unless forum_topic.present?
      self.forum_post = forum_topic.forum_posts.build(body: body, creator: user) unless forum_post.present?

      save!
    end

    def reject!(rejector = User.system)
      transaction do
        update!(status: "rejected")
        forum_updater.update("The #{bulk_update_request_link} (forum ##{forum_post.id}) has been rejected by @#{rejector.name}.") if forum_post.present?
      end
    end

    def bulk_update_request_link
      %{"bulk update request ##{id}":#{Routes.bulk_update_requests_path(search: { id: id })}}
    end
  end

  def validate_script
    script_errors(script).each { |error| errors.add(:base, error) }
  end

  # Memoize because validating the script is slow and can happen multiple times when a BUR is created.
  memoize def script_errors(_script) #: Array[String]
    processor.invalid?(:request) ? processor.errors.full_messages : []
  end

  def validate_approval
    # The approval checks look at the tags' current state, but an approved BUR that hasn't been processed yet can still
    # change it (e.g. `imply a -> b` before `alias a -> big_tag`).
    processing_burs = BulkUpdateRequest.where(status: "processing").where.not(id: id)
    # Aliases and renames also move the tags' *_(cosplay) and *_(style) tags (see TagMover), so check those too.
    moved_tags = processor.aliased_tags.flat_map { |tag| ["#{tag}_(cosplay)", "#{tag}_(style)"] }
    processing_bur = processing_burs.where_array_includes_any(:tags, tags | moved_tags).first

    # Likewise, a processing alias of a base tag could be moving this BUR's cosplay and style tags.
    base_tags = tags.map { |tag| tag.delete_suffix("_(cosplay)").delete_suffix("_(style)") } - tags
    if base_tags.present?
      processing_bur ||= processing_burs.where_array_includes_any(:tags, base_tags).find do |bur|
        bur.processor.aliased_tags.intersect?(base_tags)
      end
    end

    # A processing BUR could also add posts to a pool this BUR searches, sneaking them into this BUR. Pools aren't stored
    # on the BUR, so check them against each processing BUR. Few BURs are processing at once.
    pools = processor.affected_pools
    processing_bur ||= processing_burs.find { |bur| bur.processor.affected_pools.intersect?(pools) } if pools.present?

    if processing_bur.present?
      errors.add(:base, "Can't approve this request while BUR ##{processing_bur.id} is still being processed")
    elsif processor.invalid?(:approval)
      processor.errors.full_messages.each { |error| errors.add(:base, error) }
    end
  end

  extend SearchMethods
  include ApprovalMethods

  # Show the topic's errors instead of "Forum topic is invalid". If the forum post is being created too, the errors from
  # the topic's posts are shown by `validate_forum_post` instead.
  def validate_forum_topic
    return if forum_topic.nil? || forum_topic.valid?

    topic_errors = forum_topic.errors.reject { |error| error.attribute == :forum_posts && forum_post_changed? }
    topic_errors.each { |error| errors.add(:base, error.full_message) }
  end

  # Show the forum post's errors instead of "Forum post is invalid". Errors in the post's body are errors in the reason.
  def validate_forum_post
    return if forum_post.nil? || forum_post.valid?

    forum_post.errors.each do |error|
      if error.attribute == :body
        errors.add(:reason, error.message)
      else
        errors.add(:base, error.full_message)
      end
    end
  end

  def update_tags
    self.tags = processor.affected_tags
  end

  def processor
    @processor ||= BulkUpdateRequest::Processor.new(self)
  end

  def has_too_many_votes_to_edit?
    (forum_post&.votes&.size.presence || 0) >= 5
  end

  def is_pending?
    status == "pending"
  end

  def is_approved?
    status.in?(%w[approved processing])
  end

  def is_rejected?
    status == "rejected"
  end

  def self.available_includes
    [:user, :forum_topic, :forum_post, :approver]
  end
end
