# frozen_string_literal: true

class ForumPost < ApplicationRecord
  # Also used to cap the length of DText previews.
  MAX_BODY_LENGTH = 200_000

  # Max lines when rendered, with [expand] blocks collapsed, and in total with them expanded.
  MAX_VISIBLE_LINES = 500
  MAX_TOTAL_LINES = 1_000

  # attr_readonly :topic_id # XXX broken by accepts_nested_attributes_for in ForumTopic
  # defines :dtext_body
  dtext_attribute :body, max_lines: MAX_VISIBLE_LINES, max_total_lines: MAX_TOTAL_LINES, media_embeds: { max_embeds: 5, max_large_emojis: 5, max_small_emojis: 100, max_video_size: 1.megabyte, sfw_only: true }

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
    title: ->(_user_name) { %{#{creator.name} mentioned you in topic ##{topic_id} (#{topic.title})} },
    visible_to: ->(user) { policy(user).show? },
    body: lambda { |user_name|
      <<~EOF
        @#{creator.name} mentioned you in forum ##{id} ("#{topic.title}":[#{Routes.forum_topic_path(topic, page: forum_topic_page)}]). This is an excerpt from the message:

        [quote]
        #{DText.new(body).extract_mention("@#{user_name}")}
        [/quote]
      EOF
    },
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

    def search(params, current_user)
      q = search_attributes(params, current_user: current_user)

      # Don't split strings on spaces, since wiki titles can contain them.
      parsed = parse_search_params!(params, linked_to: params[:linked_to].is_a?(Array) ? [:string] : :string)

      if parsed[:linked_to]
        q = q.wiki_link_matches(parsed[:linked_to])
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

    # Don't let the BUR be removed from its forum post, otherwise the BUR can't be seen or voted on in the forum. Old BUR
    # posts from before BURs were embedded with [bur:id] don't contain it, so only check posts that already contain it.
    if bulk_update_request.present?
      bur_id = bulk_update_request.id
      had_bur = bur_id.in?(DText.parse_dtext_references(body_was.to_s)[:bulk_update_requests])

      if had_bur && !bur_id.in?(DText.parse_dtext_references(body)[:bulk_update_requests])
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

    moderation_reports.pending.update!(status: :handled, updater: updater)
  end

  def async_send_discord_notification
    DiscordNotificationJob.perform_later(forum_post: self)
  end

  def send_discord_notification
    return unless policy(User.anonymous).show?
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
end
