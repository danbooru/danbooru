# frozen_string_literal: true

# The notices on the post page that say the post is banned, deleted, or waiting for approval, with the reasons it was
# flagged, appealed, or disapproved.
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
end
