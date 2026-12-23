# frozen_string_literal: true

# The notice on the post page that says the post has a parent or children, with a collapsible gallery of the related posts.
class PostRelationshipNoticeComponent < ApplicationComponent
  attr_reader :post, :parent, :children, :current_user, :cookies

  delegate :link_to_wiki, to: :helpers

  # @rbs post: Post -- The post being viewed. Highlighted in the gallery.
  # @rbs parent: Post -- The parent post. The same as `post` when showing the post's own children.
  # @rbs children: Array[Post] -- The parent's children.
  # @rbs current_user: User -- The user viewing the post.
  # @rbs cookies: untyped -- The request's cookies, which remember whether the user hid the gallery.
  def initialize(post:, parent:, children:, current_user:, cookies:)
    super
    @post = post
    @parent = parent
    @children = children
    @current_user = current_user
    @cookies = cookies
  end

  def viewing_parent? #: bool
    post == parent
  end

  def notice_class #: String
    if viewing_parent?
      "post-notice-parent"
    else
      "post-notice-child"
    end
  end

  def open? #: bool
    cookies["show-relationship-previews"] != "0"
  end

  def search #: String
    "parent:#{parent.id}"
  end

  #: (Post related_post) -> String
  def preview_classes(related_post)
    class_names("inline-block align-top p-2", "current-post": related_post == post)
  end
end
