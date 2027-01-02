# frozen_string_literal: true

# The notices on the post page that say the post is banned, deleted, or waiting for approval, with the reasons it was
# flagged, appealed, or disapproved, and the buttons for approving, appealing, or undeleting it.
class PostModerationNoticeComponent < ApplicationComponent
  attr_reader :post, :current_user

  delegate :link_to_wiki, to: :helpers

  # @rbs post: Post
  # @rbs current_user: User -- The user viewing the post.
  def initialize(post:, current_user:)
    super
    @post = post
    @current_user = current_user
  end

  def notice_class #: String
    if post.in_modqueue?
      "post-notice-pending"
    else
      "post-notice-deleted"
    end
  end

  # The flag that got the post deleted. Nil if the post was deleted without being flagged.
  def deletion_flag #: PostFlag?
    @deletion_flag ||= post.flags.succeeded.last
  end

  def disapprovals #: Array[PostDisapproval]
    post.disapprovals.sort_by(&:id)
  end

  def show_disapprovals? #: bool
    (current_user.is_approver? || post.created_at < Danbooru.config.moderation_period.ago) && disapprovals.present?
  end

  #: (String reason) -> Integer
  def disapproval_count(reason)
    disapprovals.count { |disapproval| disapproval.reason == reason }
  end

  # The formatted disapproval messages, like `"bad anatomy" and "blurry"`.
  def disapproval_messages #: String
    @disapproval_messages ||= begin
      messages = disapprovals.select { |disapproval| disapproval.message.present? }
      references = DText.preprocess(messages.map(&:message))
      to_sentence(messages.map { |disapproval| safe_join(['"', disapproval.dtext_message.format_text(references: references), '"']) })
    end
  end

  def can_appeal? #: bool
    policy(post).visible? && policy(PostAppeal).create?
  end

  def can_undelete? #: bool
    policy(PostApproval).create?
  end

  # Why the appeal button is disabled. Nil if it isn't. Users can only appeal a post once.
  def appeal_tooltip #: String?
    "You already appealed this post" if post.appeals.any? { |appeal| appeal.creator_id == current_user.id }
  end

  # Why the undelete button is disabled. Nil if it isn't.
  def undelete_tooltip #: String?
    if policy(PostApproval).can_approve_post?(post)
      nil
    elsif post.uploader_id == current_user.id
      "You can't undelete your own upload"
    else
      "You already approved this post before"
    end
  end
end
