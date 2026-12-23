# frozen_string_literal: true

# The "Options" list in the sidebar of the post page, with links for everything the user can do to the post.
class PostOptionsComponent < ApplicationComponent
  attr_reader :post, :current_user

  # @rbs post: Post
  # @rbs current_user: User -- The user viewing the post.
  # @rbs return: void
  def initialize(post:, current_user:)
    super
    @post = post
    @current_user = current_user
  end

  def file_url #: String
    post.tagged_file_url(tagged_filenames: !current_user.disable_tagged_filenames?)
  end

  def large_file_url #: String
    post.tagged_large_file_url(tagged_filenames: !current_user.disable_tagged_filenames?)
  end

  # True if the post has a smaller sample that the user can switch to.
  def resizable? #: bool
    policy(post).visible? && post.has_large? && !post.is_ugoira?
  end

  def can_favorite? #: bool
    policy(Favorite.new(post: post)).create?
  end

  def favorited? #: bool
    post.favorited_by?(current_user)
  end

  def can_flag? #: bool
    policy(post).visible? && post.is_active? && policy(PostFlag).create?
  end

  def can_appeal? #: bool
    policy(post).visible? && post.is_appealable? && policy(PostAppeal).create?
  end

  # True if the user can approve the post, or undelete it if it's deleted.
  def can_approve? #: bool
    policy(PostApproval).create? && post.is_approvable?(current_user)
  end
end
