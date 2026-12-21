# frozen_string_literal: true

module PostVersionsHelper
  def post_version_diff(post_version)
    added_tags = post_version.added_tags.compact
    added_tags << "rating:#{post_version_value(post_version.rating)}" if post_version.rating_changed
    added_tags << "parent:#{post_version_value(post_version.parent_id)}" if post_version.parent_changed
    added_tags << "source:#{post_version_source(post_version.source)}" if post_version.source_changed
    removed_tags = post_version.removed_tags.compact

    # Changes that a later edit undid are marked as obsolete. Nothing is obsolete if the post no longer exists.
    post = post_version.post
    if post
      current_tags = post.tag_array + [
        "rating:#{post_version_value(post.rating)}",
        "parent:#{post_version_value(post.parent_id)}",
        "source:#{post_version_source(post.source)}",
      ]
    end

    added = added_tags.map do |name|
      obsolete = current_tags&.exclude?(name)
      tag.ins(link_to(name, posts_path(tags: name)), class: ("diff-obsolete" if obsolete))
    end

    removed = removed_tags.map do |name|
      obsolete = current_tags&.include?(name)
      tag.del(link_to(name, posts_path(tags: name)), class: ("diff-obsolete" if obsolete))
    end

    tag.span(class: "diff-list break-words") do
      safe_join(added + removed, " ")
    end
  end

  def post_version_field(post_version, field)
    value = post_version_value(post_version.send(field))
    prefix = ((field == :parent_id) ? "parent" : field.to_s)
    search = "#{prefix}:#{value}"
    display = ((field == :rating) ? post_version_value(post_version.pretty_rating) : value)
    %{<b>#{field.to_s.titleize}:</b> #{link_to(display, posts_path(tags: search))}}.html_safe
  end

  def post_version_value(value)
    value.presence || "none"
  end

  def post_version_source(source)
    if source.blank?
      "none"
    elsif source =~ %r{\Ahttps?://}i
      source
    else
      # This turns non-web sources with spaces (e.g., "File provided by the artist") into a single clickable entity.
      %{"#{source}"}
    end
  end
end
