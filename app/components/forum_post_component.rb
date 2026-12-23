# frozen_string_literal: true

class ForumPostComponent < ApplicationComponent
  MAX_DISPLAYED_REPLIES = 10

  attr_reader :forum_post, :original_forum_post_id, :dtext_references, :bur_tags, :current_user, :bur, :replies

  delegate :link_to_user, :time_ago_in_words_tagged, :data_attributes_for, to: :helpers

  with_collection_parameter :forum_post

  #: (ForumPost::ActiveRecord_Relation forum_posts, forum_topic: ForumTopic, current_user: User) -> ViewComponent::Collection
  def self.with_collection(forum_posts, forum_topic:, current_user:)
    forum_posts = forum_posts.includes(:creator, :updater, :bulk_update_request, votes: :creator)
    forum_posts = forum_posts.includes(:pending_moderation_reports) if Pundit.policy(current_user, ModerationReport).can_see_moderation_reports?

    dtext_references = DText.preprocess(forum_posts.map(&:body))
    original_forum_post_id = forum_topic.original_post&.id
    bur_tags = Tag.where(name: forum_posts.filter_map(&:bulk_update_request).flat_map(&:tags)).to_a
    replies = ForumPost.replies_for(forum_posts, current_user, limit: MAX_DISPLAYED_REPLIES + 1, forum_topic: forum_topic)

    super(forum_posts, dtext_references: dtext_references, original_forum_post_id: original_forum_post_id, bur_tags: bur_tags, replies: replies, current_user: current_user)
  end

  # @rbs forum_post: ForumPost
  # @rbs original_forum_post_id: Integer?
  # @rbs dtext_references: Hash[Symbol, Hash[untyped, untyped]]
  # @rbs bur_tags: Array[Tag]?
  # @rbs replies: Hash[Integer, Array[ForumPost]]?
  # @rbs current_user: User
  def initialize(forum_post:, original_forum_post_id: nil, dtext_references: DText.preprocess(forum_post.body), bur_tags: nil, replies: nil, current_user: User.anonymous)
    super
    @forum_post = forum_post
    @original_forum_post_id = original_forum_post_id
    @dtext_references = dtext_references
    @bur_tags = bur_tags
    @current_user = current_user
    @replies = replies ? replies.fetch(forum_post.id, []) : forum_post.replies(current_user, limit: MAX_DISPLAYED_REPLIES + 1)

    @bur = @forum_post.bulk_update_request
  end

  # Return to the same page of the topic after logging in.
  def login_and_return_path
    login_path(url: current_path_with(page: current_page_param))
  end

  def render?
    !forum_post.is_deleted? || policy(forum_post).show_deleted?
  end

  def original_post?
    forum_post.is_original_post?(original_forum_post_id)
  end

  def reported?
    policy(ModerationReport).can_see_moderation_reports? && forum_post.pending_moderation_reports.present?
  end

  def replies_count
    replies.first&.total_replies.to_i
  end

  def truncate_replies?
    replies_count > MAX_DISPLAYED_REPLIES + 1
  end

  def displayed_replies
    truncate_replies? ? replies.first(MAX_DISPLAYED_REPLIES) : replies
  end

  def remaining_replies_count
    truncate_replies? ? replies_count - MAX_DISPLAYED_REPLIES : 0
  end
end
