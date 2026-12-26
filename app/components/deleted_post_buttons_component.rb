# frozen_string_literal: true

# The buttons for appealing or undeleting a deleted post. Shown in the deleted notice on the post page.
class DeletedPostButtonsComponent < ApplicationComponent
  attr_reader :post, :current_user

  # @rbs post: Post
  # @rbs current_user: User -- The user viewing the post.
  # @rbs return: void
  def initialize(post:, current_user:)
    super
    @post = post
    @current_user = current_user
  end

  def render? #: bool
    can_appeal? || can_undelete?
  end

  def can_appeal? #: bool
    policy(post).visible? && policy(PostAppeal).create?
  end

  def can_undelete? #: bool
    policy(PostApproval).create?
  end

  # True if the user already appealed the post. Users can only appeal a post once.
  def appealed? #: bool
    post.appeals.any? { |appeal| appeal.creator_id == current_user.id }
  end

  # Why the appeal button is disabled. Nil if it isn't.
  def appeal_tooltip #: String?
    "You already appealed this post" if appealed?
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
