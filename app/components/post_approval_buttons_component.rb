# frozen_string_literal: true

# The buttons for approving, skipping, or rejecting a post in the modqueue. Shown to approvers in the modqueue and on
# the post page.
class PostApprovalButtonsComponent < ApplicationComponent
  attr_reader :post, :current_user, :shortcut

  # @rbs post: Post
  # @rbs current_user: User -- The user viewing the post.
  # @rbs shortcut: bool -- Whether the approve button has a keyboard shortcut. Only for pages with a single post.
  # @rbs return: void
  def initialize(post:, current_user:, shortcut: false)
    super
    @post = post
    @current_user = current_user
    @shortcut = shortcut
  end

  # The current user's own disapproval of the post, if they already skipped or rejected it.
  def disapproval #: PostDisapproval?
    post.disapprovals.find { |disapproval| disapproval.user_id == current_user.id }
  end

  #: (String reason) -> String
  def disapprove_path(reason)
    post_disapprovals_path(post_disapproval: { post_id: post.id, reason: reason })
  end

  def detailed_rejection_path #: String
    if disapproval.present?
      edit_post_disapproval_path(disapproval)
    else
      new_post_disapproval_path(post_disapproval: { post_id: post.id })
    end
  end
end
