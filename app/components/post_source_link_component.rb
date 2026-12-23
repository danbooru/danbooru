# frozen_string_literal: true

# An icon linking to a post's source. Shows the site's icon for web sources, or an icon linking to a source: search for
# file, text, and missing sources. Used in post tooltips, the modqueue, and similar image results.
class PostSourceLinkComponent < ApplicationComponent
  attr_reader :post, :classes, :site_icon_class

  delegate :file_lines_icon, :file_pen_icon, :link_slash_icon, to: :helpers

  # @rbs post: Post
  # @rbs classes: String? -- The CSS classes for the link.
  # @rbs site_icon_class: String -- The CSS classes for the site icon, for web sources.
  def initialize(post:, classes: nil, site_icon_class: "h-4")
    super
    @post = post
    @classes = classes
    @site_icon_class = site_icon_class
  end

  def source_search_path #: String
    escaped_source = post.source.gsub(/[\\"]/) { |char| "\\#{char}" }
    posts_path(tags: %{source:"#{escaped_source}"})
  end
end
