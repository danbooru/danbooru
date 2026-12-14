# frozen_string_literal: true

class ForumPost < ApplicationRecord
  # Also used to cap the length of DText previews.
  MAX_BODY_LENGTH = 200_000

  # Max lines when rendered, with [expand] blocks collapsed, and in total with them expanded.
  MAX_VISIBLE_LINES = 500
  MAX_TOTAL_LINES = 1_000

  # Max wiki, external, forum, and embed links in a single post.
  MAX_LINKS = 1_000

  # Max forum post and topic links in a single post. Each one adds the post to the target's list of replies.
  MAX_FORUM_LINKS = 25

  # attr_readonly :topic_id # XXX broken by accepts_nested_attributes_for in ForumTopic
  # defines :dtext_body
  dtext_attribute :body, max_lines: MAX_VISIBLE_LINES, max_total_lines: MAX_TOTAL_LINES, media_embeds: { max_embeds: 5, max_tag_request_embeds: DText::MAX_TAG_REQUEST_EMBEDS, max_large_emojis: 5, max_small_emojis: 100, max_video_size: 1.megabyte, sfw_only: true }

  belongs_to :creator, class_name: "User"
  belongs_to :updater, class_name: "User", default: -> { creator }
  belongs_to :topic, class_name: "ForumTopic", inverse_of: :forum_posts

  has_many :moderation_reports, as: :model
  has_many :reactions, as: :model, dependent: :destroy, class_name: "Reaction"
  has_many :pending_moderation_reports, -> { pending }, as: :model, class_name: "ModerationReport"
  has_many :votes, class_name: "ForumPostVote"
  has_many :mod_actions, as: :subject, dependent: :destroy
  has_one :tag_alias
  has_one :tag_implication
  has_one :bulk_update_request
  has_many :incoming_dtext_links, -> { forum_post.forum_post_link }, class_name: "DtextLink", foreign_key: :link_target, primary_key: :id
  has_many :linking_forum_posts, -> { distinct }, through: :incoming_dtext_links, source: :model, source_type: "ForumPost"

  validates :body, visible_string: true, length: { maximum: MAX_BODY_LENGTH }, if: -> { new_record? || body_changed? }
  validate :validate_body, if: :body_changed?
  validate :validate_deletion_of_original_post, if: :topic
  validate :validate_undeletion_of_post, if: :topic

  before_save :handle_reports_on_deletion
  after_create :update_topic_updated_at_on_create
  after_update :update_topic_updated_at_on_update_for_original_posts
  after_update :create_mod_action
  after_destroy :update_topic_updated_at_on_destroy
  after_create_commit :async_send_discord_notification

  deletable
  has_dtext_links :body
  mentionable(
    message_field: :body,
    title: -> { %{#{creator.name} mentioned you in topic ##{topic_id} (#{topic.title})} },
    visible_to: ->(user) { policy(user).show? },
    body: -> { %{@#{creator.name} mentioned you in forum ##{id} ("#{topic.title}":[#{Routes.forum_topic_path(topic, page: forum_topic_page)}]).} },
  )

  module SearchMethods
    def not_visible(user)
      visible(user).invert_where
    end

    def wiki_link_matches(titles)
      titles = Array.wrap(titles).map { WikiPage.normalize_title(it) }
      dtext_links = DtextLink.forum_post.wiki_link.where(link_target: titles).select(:model_id)
      bur_links = BulkUpdateRequest.where_array_includes_any(:tags, titles).select(:forum_post_id)

      where(id: dtext_links).or(where(id: bur_links))
    end

    # Posts that link to the given post, or to its topic if it's the first post. These are the post's replies.
    #
    # @param forum_post [ForumPost] The post to find replies to.
    # @return [ActiveRecord::Relation<ForumPost>]
    def linked_to_forum_post(forum_post)
      links = DtextLink.forum_post.forum_post_link.where(link_target: forum_post.id.to_s)
      links = links.or(DtextLink.forum_post.forum_topic_link.where(link_target: forum_post.topic_id.to_s)) if forum_post.is_original_post?
      where(id: links.select(:model_id)).where.not(id: forum_post.id)
    end

    def search(params, current_user)
      q = search_attributes(params, current_user: current_user)

      # Don't split strings on spaces, since wiki titles can contain them.
      parsed = parse_search_params!(params, linked_to: params[:linked_to].is_a?(Array) ? [:string] : :string, linked_to_forum_post: :integer)

      if parsed[:linked_to]
        q = q.wiki_link_matches(parsed[:linked_to])
      end

      # Look up the post through `visible`, so a hidden post gives the same empty result as one that doesn't exist.
      if parsed[:linked_to_forum_post]
        forum_post = ForumPost.visible(current_user).find_by(id: parsed[:linked_to_forum_post])
        q = forum_post ? q.linked_to_forum_post(forum_post) : q.none
      end

      q.apply_default_order(params)
    end
  end

  extend SearchMethods

  def voted?(user, score)
    votes.exists?(creator_id: user.id, score: score)
  end

  def validate_body
    return if updater&.name == Danbooru.config.system_user

    if dtext_body.more_lines_than?(MAX_VISIBLE_LINES)
      errors.add(:body, "can't be more than #{MAX_VISIBLE_LINES} lines long (put long text inside an [expand] block)")
    elsif dtext_body.more_lines_than?(MAX_TOTAL_LINES, expanded: true)
      errors.add(:body, "can't be more than #{MAX_TOTAL_LINES} lines long.")
    end

    if DtextLink.new_from_dtext(dtext_body).size > MAX_LINKS
      errors.add(:body, "can't include more than #{MAX_LINKS} links")
    end

    # Only check posts that add new forum links, so old posts over the limit can still be edited.
    forum_links = dtext_body.linked_forum_post_ids.map { [:post, it] } + dtext_body.linked_forum_topic_ids.map { [:topic, it] }
    old_forum_links = dtext_body_was.linked_forum_post_ids.map { [:post, it] } + dtext_body_was.linked_forum_topic_ids.map { [:topic, it] }
    if forum_links.size > MAX_FORUM_LINKS && (forum_links - old_forum_links).present?
      errors.add(:body, "can't include more than #{MAX_FORUM_LINKS} links to forum posts or topics")
    end

    # Don't let the BUR be removed from its forum post, otherwise the BUR can't be seen or voted on in the forum. Old BUR
    # posts from before BURs were embedded with [bur:id] don't contain it, so only check posts that already contain it.
    if bulk_update_request.present?
      bur_id = bulk_update_request.id
      had_bur = bur_id.in?(dtext_body_was.embedded_bur_ids)

      if had_bur && !bur_id.in?(dtext_body.embedded_bur_ids)
        errors.add(:body, "must contain [bur:#{bulk_update_request.id}]")
      end
    end
  end

  def validate_deletion_of_original_post
    if is_original_post? && is_deleted? && !topic.is_deleted?
      errors.add(:base, "Can't delete original post without deleting the topic first")
    end
  end

  def validate_undeletion_of_post
    if topic.is_deleted? && !is_deleted?
      errors.add(:base, "Can't undelete post without undeleting the topic first")
    end
  end

  def update_topic_updated_at_on_create
    if topic
      # need to do this to bypass the topic's original post from getting touched
      ForumTopic.where(id: topic.id).update_all(["updater_id = ?, response_count = response_count + 1, updated_at = ?", creator.id, Time.now])
      topic.response_count += 1
    end
  end

  def update_topic_updated_at_on_update_for_original_posts
    if is_original_post?
      topic.touch
    end
  end

  def delete!(updater = CurrentUser.user)
    update(is_deleted: true, updater: updater)
    update_topic_updated_at_on_delete
  end

  def undelete!(updater = CurrentUser.user)
    update(is_deleted: false, updater: updater)
    update_topic_updated_at_on_undelete
  end

  def update_topic_updated_at_on_delete
    max = ForumPost.where(topic_id: topic.id, is_deleted: false).order(updated_at: :desc).first
    if max
      ForumTopic.where(id: topic.id).update_all(["updated_at = ?, updater_id = ?", max.updated_at, max.updater_id])
    end
  end

  def update_topic_updated_at_on_undelete
    if topic
      ForumTopic.where(id: topic.id).update_all(["updater_id = ?, updated_at = ?", CurrentUser.id, Time.now])
    end
  end

  def update_topic_updated_at_on_destroy
    max = ForumPost.where(topic_id: topic.id, is_deleted: false).order(updated_at: :desc).first
    if max
      ForumTopic.where(id: topic.id).update_all(["response_count = response_count - 1, updated_at = ?, updater_id = ?", max.updated_at, max.updater_id])
    else
      ForumTopic.where(id: topic.id).update_all("response_count = response_count - 1")
    end

    topic.response_count -= 1
  end

  def create_mod_action
    if saved_change_to_is_deleted == [false, true] && creator != updater
      ModAction.log("deleted #{dtext_shortlink}", :forum_post_delete, subject: self, user: updater)
    elsif creator != updater
      ModAction.log("updated #{dtext_shortlink}", :forum_post_update, subject: self, user: updater)
    end
  end

  def quoted_response
    DText.new(body).quote(self)
  end

  def forum_topic_page
    (ForumPost.where("topic_id = ? and created_at <= ?", topic_id, created_at).count / Danbooru.config.posts_per_page.to_f).ceil
  end

  def is_original_post?(original_post_id = nil)
    if original_post_id
      id == original_post_id
    else
      ForumPost.exists?(["id = ? and id = (select _.id from forum_posts _ where _.topic_id = ? order by _.id asc limit 1)", id, topic_id])
    end
  end

  def handle_reports_on_deletion
    return unless moderation_reports.pending.present? && is_deleted_change == [false, true]

    moderation_reports.pending.order(:id).lock.update!(status: :handled, updater: updater)
  end

  def async_send_discord_notification
    DiscordNotificationJob.perform_later(forum_post: self)
  end

  def send_discord_notification
    return unless policy(User.anonymous).show?
    return if topic.category == "Contests" && !creator.is_moderator?
    DiscordWebhookService.new.post_message(self)
  end

  def build_response
    dup.tap do |x|
      x.body = quoted_response
    end
  end

  def dtext_shortlink(**_options)
    "forum ##{id}"
  end

  def self.available_includes
    [:creator, :updater, :topic, :dtext_links, :votes, :tag_alias, :tag_implication, :bulk_update_request]
  end

  # Load whether each post is the first post in its topic, as `post.original_post`. Faster than `is_original_post?`, which
  # does a query per post, or preloading `topic: :original_post`, which loads the full first post of every topic.
  #
  # @return [ActiveRecord::Relation<ForumPost>]
  def self.with_original_post_flag
    fp = Arel::Table.new(:forum_posts, as: "fp")
    first_post_id = fp.project(fp[:id].minimum).where(fp[:topic_id].eq(arel_table[:topic_id]))
    select(arel_table[:id].eq(first_post_id).as("original_post"))
  end

  # @param current_user [User] The user to check visibility for.
  # @param limit [Integer] The maximum number of replies to load.
  # @return [Array<ForumPost>] See `replies_for`.
  def replies(current_user, limit:)
    ForumPost.replies_for([self], current_user, limit: limit, forum_topic: topic).fetch(id, [])
  end

  # Batch-load visible, undeleted forum posts that link to each given forum post.
  #
  # @param forum_posts [Array<ForumPost>] The target forum posts.
  # @param current_user [User] The user to check visibility for.
  # @param limit [Integer] The maximum number of replies to load for each post.
  # @param forum_topic [ForumTopic] The posts' topic. Links to it count as links to its original post.
  # @return [Hash<Integer, Array<ForumPost>>] Map of target post ID to the newest `limit` posts linking to it, newest
  #   first. Each post has `total_replies`, the total number of visible posts linking to the target.
  def self.replies_for(forum_posts, current_user, limit:, forum_topic:)
    post_ids = forum_posts.filter_map(&:id)
    return {} if post_ids.empty?

    # Find links to any of these posts, plus links to the topic itself when its opening post is included.
    original_post_id = forum_topic.original_post&.id
    links = DtextLink.forum_post.forum_post_link.where(link_target: post_ids.map(&:to_s))
    links = links.or(DtextLink.forum_post.forum_topic_link.where(link_target: forum_topic.id.to_s)) if post_ids.include?(original_post_id)

    # The post each link points to, with links to the topic counting as links to its first post. Drop self-links, and
    # posts that link to the same target more than once.
    dtext_links = DtextLink.arel_table
    target_id = Arel::Nodes::Case.new(dtext_links[:link_type]).when(DtextLink.link_types[:forum_topic_link]).then(original_post_id.to_s).else(dtext_links[:link_target])
    model_id = Arel::Nodes::NamedFunction.new("CAST", [dtext_links[:model_id].as(Arel.sql("text"))])
    links = links.where(model_id.not_eq(target_id)).select(dtext_links[:model_id], target_id.as("target_id")).distinct.arel.as("links")

    # Number the visible replies to each target from newest to oldest, so only the newest `limit` are loaded.
    ranked = undeleted.visible(current_user).joins(arel_table.join(links).on(links[:model_id].eq(arel_table[:id])).join_sources).select(
      :id, :topic_id, links[:target_id],
      Arel.sql("row_number() OVER (PARTITION BY links.target_id ORDER BY forum_posts.id DESC) AS rank"),
      Arel.sql("count(*) OVER (PARTITION BY links.target_id) AS total_replies"),
    )

    replies = unscoped.from(ranked, :forum_posts).where(rank: ..limit).select(:id, :topic_id, :target_id, :total_replies).with_original_post_flag
    replies.order(id: :desc).group_by { it.target_id.to_i }
  end
end
