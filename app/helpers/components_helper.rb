# frozen_string_literal: true

module ComponentsHelper
  def post_preview(post, fit: :fixed, **options, &block)
    render PostPreviewComponent.new(post: post, fit: fit, **options), &block
  end

  # Render a set of posts as thumbnail gallery.
  #
  # @rbs posts: (Post::ActiveRecord_Relation | Array[Post])? -- A set of posts, or nil if the search timed out.
  # @rbs **options: untyped -- A hash of options for the PostGalleryComponent and PostPreviewComponent.
  def render_post_gallery(posts, **options, &_block)
    return tag.p("The search timed out.") if posts.nil?

    render(PostGalleryComponent.new(**options)) do |gallery|
      posts.each do |post|
        gallery.with_post(post: post, size: gallery.size, **options)
      end

      if block_given?
        yield(gallery, posts)
      end
    end
  end

  def render_comment(comment, current_user:, **options)
    render CommentComponent.new(comment: comment, current_user: current_user, **options)
  end

  def render_comment_section(post, current_user:, **options)
    render CommentSectionComponent.new(post: post, current_user: current_user, **options)
  end

  def render_post_votes(post, current_user:)
    render PostVotesComponent.new(post: post, current_user: current_user)
  end

  def render_post_votes_tooltip(post, current_user:)
    render PostVotesTooltipComponent.new(post: post, current_user: current_user)
  end

  def render_comment_votes_tooltip(comment, current_user:)
    render CommentVotesTooltipComponent.new(comment: comment, current_user: current_user)
  end

  def render_favorites_tooltip(post, current_user:)
    render FavoritesTooltipComponent.new(post: post, current_user: current_user)
  end

  def render_post_navbar(post, current_user:, search: nil)
    render PostNavbarComponent.new(post: post, current_user: current_user, search: search)
  end

  def render_source_data(source, **options)
    render SourceDataComponent.new(source: source, **options)
  end

  # A horizontal tag list, with tags grouped by category. Used in post
  # tooltips, on the comments index, and in the modqueue.
  def render_inline_tag_list(post, **options)
    render_inline_tag_list_from_names(post.tag_array, **options)
  end

  # @rbs tags_by_name: Hash[String, Tag]? -- The tags for the whole page, keyed by name, to avoid a query per tag list.
  #   Tags not in the hash are shown as new, empty tags.
  def render_inline_tag_list_from_names(tag_names, tags_by_name: nil, **options)
    tag_lookup = tags_by_name || Tag.where(name: tag_names).index_by(&:name)
    tags = tag_names.map { |name| tag_lookup.fetch(name) { Tag.new(name: name).freeze } }
    render InlineTagListComponent.new(tags: tags, **options)
  end

  # A vertical tag list, with tags split into categories. Used on post show pages.
  def render_categorized_tag_list(post, **options)
    render CategorizedTagListComponent.new(tags: post.tags, **options)
  end

  def render_tag_change_notice(tag:, current_user:)
    render TagChangeNoticeComponent.new(tag: tag, current_user: current_user)
  end

  def numbered_paginator(records)
    if records.paginator_mode == :numbered
      render NumberedPaginatorComponent.new(records: records)
    else
      render SequentialPaginatorComponent.new(records: records)
    end
  end

  def help_tooltip(content = nil, icon: help_icon, **options, &_block)
    content = yield if block_given?
    render HelpTooltipComponent.new(icon, content, **options)
  end
end
