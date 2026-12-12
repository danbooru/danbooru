# frozen_string_literal: true

# The tooltip that displays when you hover over a tag, or a link to a wiki page without a tag, like a help page.
class TagTooltipComponent < ApplicationComponent
  extend Memoist

  attr_reader :tag, :wiki_page, :current_user

  delegate :humanized_number, :link_to_wiki_or_artist, :link_to_tags, to: :helpers
  delegate :aliased_tag, :is_aliased?, to: :tag, allow_nil: true

  # @rbs current_user: User -- The user viewing the tooltip.
  # @rbs tag: Tag? -- The tag to show, or nil to show a wiki page without a tag.
  # @rbs wiki_page: WikiPage? -- The wiki page to show. Defaults to the tag's wiki page.
  def initialize(current_user:, tag: nil, wiki_page: tag&.wiki_page)
    super
    @tag = tag
    @wiki_page = wiki_page
    @current_user = current_user
  end

  # @rbs return: { excerpt: ActiveSupport::SafeBuffer?, embed: Nokogiri::XML::Node? }? -- See `WikiPage#tooltip_excerpt`.
  memoize def excerpt
    wiki_page&.tooltip_excerpt(current_user:)
  end

  # @rbs return: ActiveSupport::SafeBuffer? -- The wiki page's text up to the first header, as HTML.
  def excerpt_text
    excerpt&.dig(:excerpt)
  end

  # @rbs return: Nokogiri::XML::Node? -- The wiki page's first SFW media embed. Not shown for artists.
  def embed
    excerpt&.dig(:embed) unless tag.present? && tag.artist?
  end

  # @rbs return: ActiveSupport::SafeBuffer? -- The rendered media embed's HTML.
  def embed_html
    embed&.to_html&.html_safe
  end

  # Only place the embed above the text (instead of beside it) if it's substantially wider than tall
  def horizontal_embed?
    image = embed&.at_css("img")
    image.present? && image["width"].to_i > image["height"].to_i * 2
  end

  # @rbs return: bool -- true if the tag is an artist tag without a meaningful wiki page.
  def artist_without_wiki?
    tag.present? && tag.artist? && excerpt_text.blank?
  end

  # @rbs return: bool -- true if the user can create the wiki page, or edit it if it exists.
  def can_edit_wiki_page?
    wiki_page.present? ? policy(wiki_page).edit? : policy(WikiPage).new?
  end

  # @rbs return: bool -- true if the small edit button should be displayed
  def display_edit_button?
    return false if is_aliased?
    return false if artist_without_wiki? # we don't want to encourage these
    can_edit_wiki_page?
  end

  # @rbs return: String -- The path to edit the wiki page, or to create it if it doesn't exist yet.
  def wiki_page_edit_path
    wiki_page.present? ? edit_wiki_page_path(wiki_page) : new_wiki_page_path(wiki_page: { title: tag.name })
  end

  # @rbs return: Array[Tag] -- The tags this tag implicates, sorted by name.
  memoize def implication_tags
    return [] if tag.blank?
    Tag.where(name: tag.antecedent_implications.select(:consequent_name)).order(:name).to_a
  end

  # @rbs return: String -- The link to the full list of the tag's implications.
  def implication_tags_url
    tag_implications_path(search: { antecedent_name: tag.name, status: "active", order: "name" })
  end
end
