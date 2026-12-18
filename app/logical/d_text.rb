# frozen_string_literal: true

require "cgi"
require "dtext" # Load the C extension.

# The DText class handles Danbooru's markup language, DText. Parsing DText is
# handled by the DTextRagel class in the dtext_rb gem.
#
# @see https://github.com/evazion/dtext_rb
# @see https://danbooru.donmai.us/wiki_pages/help:dtext
class DText
  extend Memoist

  DEFAULT_EMOJI_MAP = Danbooru.config.dtext_emojis
  DEFAULT_EMOJI_LIST = DEFAULT_EMOJI_MAP.keys.map(&:downcase)

  # Maximum number of [ta:N], [ti:N], and [bur:N] embeds expanded per message.
  MAX_TAG_REQUEST_EMBEDS = 3

  # post #1234, pixiv #1234, etc. The canonical list is in lib/dtext_rb/ext/dtext/dtext.cpp.rl.
  SHORTLINKS = %w[
    alias appeal artist asset ban bur comment dmail favgroup feedback flag forum implication mod\ action modreport
    media\ asset note pool post topic user wiki
    issue pull commit
    artstation deviantart gelbooru nijie pawoo pixiv sankaku seiga twitter yandere
  ]

  attr_reader :dtext, :inline, :disable_mentions, :media_embeds, :base_url, :domain, :alternate_domains, :emoji_list, :emoji_map, :max_lines, :max_total_lines, :options

  # Preprocess a set of DText messages and collect all tag, artist, wiki page, post, and media asset references. Called
  # before rendering a collection of DText messages (e.g. comments or forum posts) to do all database lookups in one batch.
  #
  # @param [Array<String>] a list of DText strings
  # @return [Hash<Symbol, Hash>] The referenced wiki pages, tags, artists, posts, media assets, and tag requests, indexed by title, name, or id.
  def self.preprocess(dtext_messages)
    references = Hash.new { |hash, key| hash[key] = [] }
    Array.wrap(dtext_messages).each do |message|
      parse_dtext_references(message).each { |key, values| references[key].concat(values) }
    end
    references.transform_values!(&:uniq)

    tag_aliases = TagAlias.where(id: references[:tag_aliases]).to_a
    tag_implications = TagImplication.where(id: references[:tag_implications]).to_a
    bulk_update_requests = BulkUpdateRequest.includes(:approver).where(id: references[:bulk_update_requests]).to_a

    references[:wiki_pages] += tag_aliases.pluck(:antecedent_name, :consequent_name).flatten
    references[:wiki_pages] += tag_implications.pluck(:antecedent_name, :consequent_name).flatten
    references[:wiki_pages] += bulk_update_requests.pluck(:tags).flatten
    references[:wiki_pages].uniq!

    wiki_pages = WikiPage.where(title: references[:wiki_pages]).index_by(&:title)
    tags = Tag.where(name: references[:wiki_pages]).index_by(&:name)
    artists = Artist.where(name: references[:wiki_pages]).index_by(&:name)
    media_assets = MediaAsset.includes(:post, :replaced_posts).where(id: references[:media_assets]).index_by(&:id)
    posts = Post.includes(:media_asset).where(id: references[:posts]).index_by(&:id)

    tag_aliases = tag_aliases.index_by(&:id)
    tag_implications = tag_implications.index_by(&:id)
    bulk_update_requests = bulk_update_requests.index_by(&:id)

    { wiki_pages:, tags:, artists:, media_assets:, posts:, tag_aliases:, tag_implications:, bulk_update_requests: }
  end

  # @param dtext [String] The DText input.
  # @param inline [Boolean] If true, allow only inline constructs. Ignore block-level constructs, such as paragraphs, quotes, lists, and tables.
  # @param disable_mentions [Boolean] If true, don't parse @mentions.
  # @param media_embeds [Boolean] If true, allow `!post #123` syntax for embedding images.
  # @param base_url [String, nil] If present, convert relative URLs to absolute URLs.
  # @param domain [String, nil] If present, treat links to this domain as internal links rather than external links.
  # @param alternate_domains [Array<String>] A list of additional domains for this site where direct links will be converted to shortlinks
  #   (e.g on betabooru.donmai.us, https://danbooru.donmai.us/posts/1234 is converted to post #1234).
  # @param emoji_map [Hash<String, String>] A hash of emoji (name, value) pairs. The emoji `:name:` is replaced with the value (which may be an HTML <img> or a plaintext emoji).
  # @param emoji_list [Array<String>] The list of valid emoji names.
  # @param max_length [Integer, nil] If present, raise a `DText::Error` if the input is longer than this many characters.
  # @param max_lines [Integer, nil] If present, cut off the HTML output past this many lines, counting [expand] blocks as one line.
  # @param max_total_lines [Integer, nil] If present, cut off the HTML output past this many lines, including the contents of [expand] blocks.
  # @raise [DText::Error] If the input is longer than `max_length`.
  def initialize(dtext, inline: false, disable_mentions: false, media_embeds: false, base_url: Rails.application.config.relative_url_root, domain: Danbooru::URL.parse!(Danbooru.config.canonical_url).host, alternate_domains: Danbooru.config.alternate_domains, emoji_map: DEFAULT_EMOJI_MAP, emoji_list: DEFAULT_EMOJI_LIST, max_length: nil, max_lines: nil, max_total_lines: nil)
    raise Error, "DText is too long (max: #{max_length} characters)" if max_length && dtext.to_s.length > max_length

    @dtext = dtext
    @inline = inline
    @disable_mentions = disable_mentions
    @media_embeds = media_embeds
    @base_url = base_url
    @domain = domain
    @alternate_domains = alternate_domains
    @emoji_map = emoji_map
    @emoji_list = emoji_list
    @max_lines = max_lines
    @max_total_lines = max_total_lines
    @options = { inline:, disable_mentions:, media_embeds:, base_url:, domain:, alternate_domains:, emoji_list: }
  end

  # Convert a string of DText to HTML.
  #
  # Rendering DText may require looking up records in the database. The `references` parameter should contain all the
  # database records needed to render this piece of DText. This is used to batch together database lookups when
  # rendering a collection of DText messages on a page (e.g. comments or forum posts).
  #
  # @param references [Hash<Symbol, Hash>] The database records needed to render this DText, as returned by `DText.preprocess`.
  # @param current_user [User] The user viewing the DText (used for determining visibility of media embeds).
  # @param static [Boolean] If true, render media embeds as static thumbnails instead of playable videos.
  # @return [String, nil] The HTML output
  def format_text(references: DText.preprocess([dtext]), current_user: User.anonymous, static: false)
    return nil if dtext.nil?

    fragment = parsed_html.dup
    truncated = [[max_lines, false], [max_total_lines, true]].map do |limit, expanded|
      next false if limit.nil? || DText.count_lines(fragment, limit + 1, expanded:) <= limit

      DText.truncate_lines!(fragment, limit, expanded:)
      true
    end.any?

    fragment.xpath("descendant::media-embed").each do |node|
      replace_media_embed!(node, posts: references[:posts], media_assets: references[:media_assets], current_user:, static:)
    end

    seen = Set.new
    fragment.xpath("descendant::tag-request-embed").each do |node|
      expand = seen.size < MAX_TAG_REQUEST_EMBEDS && seen.add?([node["data-type"], node["data-id"].to_i])
      replace_tag_request_embed!(node, tag_aliases: references[:tag_aliases], tag_implications: references[:tag_implications], bulk_update_requests: references[:bulk_update_requests], expand:)
    end

    fragment.xpath(Nokogiri::CSS.xpath_for("a.dtext-wiki-link", prefix: "descendant::").first).each do |node|
      replace_wiki_link!(node, wiki_pages: references[:wiki_pages], tags: references[:tags], artists: references[:artists])
    end

    fragment.xpath("descendant::emoji").each do |node|
      replace_emoji!(node)
    end

    fragment.add_child(%{<p class="dtext-truncated"><em>This message is too long and has been cut off.</em></p>}) if truncated
    fragment.to_s.html_safe
  rescue DText::Error
    ""
  end

  # Replace an <a class="dtext-wiki-link"> tag with a colorized link.
  def replace_wiki_link!(node, wiki_pages:, tags:, artists:)
    path = Addressable::URI.parse(node["href"]).path
    name = path[%r!/wiki_pages/(.*)\z!i, 1]
    name = CGI.unescape(name)
    name = WikiPage.normalize_title(name)
    wiki = wiki_pages[name]
    tag = tags[name]
    artist = artists[name]

    if tag.present?
      node["class"] += " tag-type-#{tag.category}"
      node["data-tag-name"] = tag.name
    end

    if tag.present? && tag.artist?
      node["href"] = Routes.show_or_new_artists_path(name: name)

      if artist.blank?
        node["class"] += " dtext-artist-does-not-exist"
        node["title"] = "This artist page does not exist"
      elsif artist.is_deleted?
        node["class"] += " dtext-artist-does-not-exist"
        node["title"] = "This artist page has been deleted"
      end
    else
      if wiki.blank?
        node["class"] += " dtext-wiki-does-not-exist"
        node["title"] = "This wiki page does not exist"
      elsif wiki.is_deleted?
        node["class"] += " dtext-wiki-does-not-exist"
        node["title"] = "This wiki page has been deleted"
      end

      if tag.blank? && wiki.present? && !wiki.is_deleted?
        node["data-wiki-page-title"] = wiki.title
      end

      if tag.present? && tag.empty?
        node["class"] += " dtext-tag-empty"
        node["title"] ||= "This wiki page does not have a tag"
      end
    end
  end

  # Replace a <media-embed> tag with an embedded image or video.
  #
  # Example:
  #
  #     <media-embed data-type="post" data-id="1234">Caption.</media-embed>
  #
  # Produces:
  #
  #     <article class="dtext-media-embed" data-type="post" data-id="1234">
  #       <div class="media-embed-image">
  #         <a href="/posts/1234">
  #           <img src="http://cdn.donmai.us/[...].jpg" width="123" height="456">
  #         </a>
  #       </div>
  #       <div class="media-embed-caption">Caption.</div>
  #     </article>
  def replace_media_embed!(node, posts:, media_assets:, current_user:, static: false)
    type = node["data-type"]
    id = node["data-id"].to_i
    caption = node.inner_html.presence

    if type == "post"
      asset = posts[id]&.media_asset
      href = Routes.post_path(id)
    else
      asset = media_assets[id]
      href = Routes.media_asset_path(id)
    end

    node.name = "article"
    node["class"] = "dtext-media-embed w-fit h-fit sm:mx-auto"
    node["data-type"] = type
    node["data-id"] = id

    if asset.nil? || !asset.active? || asset.is_flash? || !asset.policy(current_user).can_see_image?
      link_attributes = %{class="inactive-link flex items-center justify-center border rounded max-w-150px w-full aspect-square"}
      asset_html = %{<a #{link_attributes} href="#{href}">#{ApplicationController.helpers.image_icon}</a>}
      caption ||= "This #{type} is unavailable."
    elsif asset.is_image? || ((asset.is_ugoira? || asset.is_video?) && static)
      variant = asset.variant(:"720x720")
      asset_html = %{<a class="inline-block" href="#{href}"><img src="#{variant.file_url}" width="#{variant.width}" height="#{variant.height}"></a>}
    elsif asset.is_ugoira?
      asset_html = ApplicationController.new.view_context.render(VideoComponent.new(asset, default_quality: :sample))
    elsif asset.is_video?
      asset_html = ApplicationController.new.view_context.render(VideoComponent.new(asset, muted: true))
    end

    node.inner_html  = %{<div class="media-embed-image">#{asset_html}</div>}
    node.inner_html += %{<div class="media-embed-caption p-2 text-xs text-center text-muted text-balance">#{caption}</div>} if caption.present?
  end

  # Replace a <tag-request-embed> node with the contents of the alias, implication, or bulk update request.
  def replace_tag_request_embed!(node, tag_aliases:, tag_implications:, bulk_update_requests:, expand: true)
    type = node["data-type"]
    id = node["data-id"].to_i

    if !expand
      shortlink = { "tag-alias" => "alias", "tag-implication" => "implication", "bulk-update-request" => "BUR" }[type]
      node.replace(DText.parse("#{shortlink} ##{id}"))
      return
    end

    case type
    when "tag-alias"
      request = tag_aliases[id]
    when "tag-implication"
      request = tag_implications[id]
    when "bulk-update-request"
      request = bulk_update_requests[id]
    end

    body = case request
    when TagAlias, TagImplication
      if request.active?
        "#{request.relationship} ##{id} [[#{request.antecedent_name}]] -> [[#{request.consequent_name}]] has been approved."
      elsif request.retired?
        "#{request.relationship} ##{id} [[#{request.antecedent_name}]] -> [[#{request.consequent_name}]] has been retired."
      elsif request.deleted?
        "#{request.relationship} ##{id} [[#{request.antecedent_name}]] -> [[#{request.consequent_name}]] has been rejected."
      else # should never happen
        "#{request.relationship} ##{id} [[#{request.antecedent_name}]] -> [[#{request.consequent_name}]] has an unknown status."
      end
    when BulkUpdateRequest
      bur = request

      if bur.script.size < 700
        embedded_script = bur.processor.to_dtext
      else
        embedded_script = "[expand]#{bur.processor.to_dtext}[/expand]"
      end

      case bur.status
      when "approved"
        "BUR ##{id} has been approved by <@#{bur.approver&.name}>.\n\n#{embedded_script}"
      when "pending"
        "BUR ##{id} is pending approval.\n\n#{embedded_script}"
      when "rejected"
        "BUR ##{id} has been rejected.\n\n#{embedded_script}"
      when "processing"
        "BUR ##{id} is being processed.\n\n#{embedded_script}"
      when "failed"
        "BUR ##{id} has failed.\n\n#{embedded_script}"
      else # should never happen
        "BUR ##{id} has an unknown status.\n\n#{embedded_script}"
      end
    when nil
      "#{type.tr("-", " ")} ##{id} does not exist."
    end

    html = DText.parse(body)
    node.replace(html)
  end

  # Insert the emoji value into an <emoji> node.
  def replace_emoji!(node)
    lowercase_name = node["data-name"]
    proper_name, value = emoji_map.find { |name, _| name.casecmp?(lowercase_name) }

    node["title"] = ":#{proper_name}:"
    node["data-mode"] = "inline" if inline
    node.inner_html = value
  end

  # Return the DText parsed to HTML. This is before the HTML is rewritten to colorize wiki links and replace
  # <media-embed> and <tag-request-embed> tags.
  #
  # @return [String] The HTML.
  memoize def to_html
    DText.parse(dtext, inline:, disable_mentions:, media_embeds:, base_url:, domain:, internal_domains: [domain, *alternate_domains].compact_blank, emoji_list:)
  end

  # Return the DText after parsing it to a Nokogiri HTML5 object.
  #
  # @return [Nokogiri::HTML5::DocumentFragment] The parsed HTML.
  memoize def parsed_html
    DText.parse_html(to_html)
  end

  # Return a list of user names mentioned in a string of DText. Ignore mentions in [quote] blocks.
  #
  # @return [Array<String>] The list of mentioned user names.
  memoize def mentions
    nodes = parsed_html.xpath(Nokogiri::CSS.xpath_for("a.dtext-user-mention-link", prefix: "descendant::").first).select do |mention|
      mention.ancestors.none? { |ancestor| ancestor.name == "blockquote" }
    end

    nodes.pluck("data-user-name").map { |name| User.normalize_name(name) }.uniq
  end

  # Return a list of wiki pages mentioned in a string of DText.
  #
  # @param text [String] the string of DText
  # @return [Array<String>] the list of wiki page names
  memoize def wiki_titles
    DText.parse_html(format_text).xpath(Nokogiri::CSS.xpath_for("a.dtext-wiki-link", prefix: "descendant::").first).pluck("href").map do |href|
      title = href[%r{(?:/wiki_pages/|/artists/show_or_new\?name=)(.*)\z}i, 1]
      title = CGI.unescape(title)
      title = WikiPage.normalize_title(title)
      title
    end.uniq
  end

  # @return [Array<Nokogiri::HTML5::Node>] The list of media embeds in this DText.
  memoize def embedded_media
    parsed_html.xpath("descendant::media-embed")
  end

  # @return [Array<Nokogiri::HTML5::Node>] The list of tag request embeds in this DText.
  memoize def embedded_tag_requests
    parsed_html.xpath("descendant::tag-request-embed")
  end

  # @return [Array<Integer>] The list of bulk update request IDs used by tag request embeds in this DText.
  memoize def embedded_bur_ids
    embedded_tag_requests.select { |node| node["data-type"] == "bulk-update-request" }.pluck("data-id").map(&:to_i).uniq
  end

  # @return [Array<Integer>] The list of post IDs used by media embeds in this DText.
  memoize def embedded_post_ids
    embedded_media.select { |node| node["data-type"] == "post" }.pluck("data-id").map(&:to_i).uniq
  end

  # @return [Array<Integer>] The list of media asset IDs used by media embeds in this DText.
  memoize def embedded_media_asset_ids
    embedded_media.select { |node| node["data-type"] == "asset" }.pluck("data-id").map(&:to_i).uniq
  end

  # @return [Array<Post>] The list of posts used by media embeds in this DText.
  memoize def embedded_posts
    Post.where(id: embedded_post_ids)
  end

  # @return [Array<MediaAsset>] The list of media assets used by media embeds in this DText.
  memoize def embedded_media_assets
    MediaAsset.where(id: embedded_media_asset_ids)
  end

  # @return [Array<String>] The list of emoji names used by this DText (normalized to lowercase).
  memoize def emoji_names
    parsed_html.xpath("descendant::emoji").pluck("data-name")
  end

  # @return [Array<String>] The list of block (large) emojis used by this DText.
  memoize def block_emoji_names
    parsed_html.xpath("descendant::emoji").select { |node| node["data-mode"] == "block" }.pluck("data-name")
  end

  # @return [Array<String>] The list of inline (small) emojis used by this DText.
  memoize def inline_emoji_names
    parsed_html.xpath("descendant::emoji").select { |node| node["data-mode"] == "inline" }.pluck("data-name")
  end

  # Return a hash of the wiki pages, posts, media assets, aliases, implications, and BURs referenced by a string of DText.
  #
  # @param text [String] the string of DText
  # @return [Hash<Symbol, Array<String, Integer>>] The set of items referenced in the DText.
  def self.parse_dtext_references(text)
    html = DText.parse(text)
    fragment = DText.parse_html(html)

    # Use one XPath query because `DocumentFragment#css` runs a separate query for each top-level node, which is slow
    # for messages with thousands of paragraphs.
    nodes = fragment.xpath(Nokogiri::CSS.xpath_for("a.dtext-wiki-link, media-embed, tag-request-embed", prefix: "descendant::").join(" | "))
    embed_ids = ->(name, type) { nodes.select { |node| node.name == name && node["data-type"] == type }.pluck("data-id").map(&:to_i).uniq }

    wiki_pages = nodes.select { |node| node.name == "a" }.map do |node|
      title = node["href"][%r{/wiki_pages/(.*)\z}i, 1]
      title = CGI.unescape(title)
      title = WikiPage.normalize_title(title)
      title
    end

    # <media-embed data-type="post" data-id="1234"></media-embed>
    # <tag-request-embed data-type="bulk-update-request" data-id="1234"></tag-request-embed>
    posts = embed_ids["media-embed", "post"]
    media_assets = embed_ids["media-embed", "asset"]

    tag_request_embeds = nodes.select { |node| node.name == "tag-request-embed" }.map { |node| [node["data-type"], node["data-id"].to_i] }.uniq.first(MAX_TAG_REQUEST_EMBEDS)
    tag_aliases = tag_request_embeds.filter_map { |type, id| id if type == "tag-alias" }
    tag_implications = tag_request_embeds.filter_map { |type, id| id if type == "tag-implication" }
    bulk_update_requests = tag_request_embeds.filter_map { |type, id| id if type == "bulk-update-request" }

    { wiki_pages:, posts:, media_assets:, tag_aliases:, tag_implications:, bulk_update_requests: }
  rescue DText::Error
    { wiki_pages: [], posts: [], media_assets: [], tag_aliases: [], tag_implications: [], bulk_update_requests: [] }
  end

  # Return a list of external links mentioned in a string of DText.
  #
  # @param text [String] the string of DText
  # @return [Array<String>] the list of external URLs
  memoize def external_links
    parsed_html.xpath(Nokogiri::CSS.xpath_for("a.dtext-external-link", prefix: "descendant::").first).pluck("href").uniq
  end

  # Return a list of forum post IDs linked in a string of DText (e.g. `forum #123` or bare `/forum_posts/123` URLs).
  #
  # @return [Array<Integer>] the list of linked forum post IDs
  memoize def linked_forum_post_ids
    parsed_html.xpath(Nokogiri::CSS.xpath_for("a.dtext-forum-post-id-link", prefix: "descendant::").first).filter_map do |node|
      # e.g. "/forum_posts/1234" or "/danbooru/forum_posts/1234"
      id = node["href"][%r{/forum_posts/(\d+)}, 1]&.to_i
      id if id&.positive?
    end.uniq
  end

  # Return a list of forum topic IDs linked in a string of DText (e.g. `topic #123`, `topic #123/p2`, or bare
  # `/forum_topics/123` URLs).
  #
  # @return [Array<Integer>] the list of linked forum topic IDs
  memoize def linked_forum_topic_ids
    parsed_html.xpath(Nokogiri::CSS.xpath_for("a.dtext-forum-topic-id-link", prefix: "descendant::").first).filter_map do |node|
      # e.g. "/forum_topics/1234", "/forum_topics/1234?page=2", or "/danbooru/forum_topics/1234"
      id = node["href"][%r{/forum_topics/(\d+)}, 1]&.to_i
      id if id&.positive?
    end.uniq
  end

  # Return whether the two pieces of DText have the same set of links and media embeds.
  #
  # @param other [DText] The other piece of DText.
  # @return [Boolean]
  def links_differ?(other)
    wiki_titles.to_set != other.wiki_titles.to_set ||
      external_links.to_set != other.external_links.to_set ||
      embedded_post_ids.to_set != other.embedded_post_ids.to_set ||
      embedded_media_asset_ids.to_set != other.embedded_media_asset_ids.to_set ||
      linked_forum_post_ids.to_set != other.linked_forum_post_ids.to_set ||
      linked_forum_topic_ids.to_set != other.linked_forum_topic_ids.to_set
  end

  # Rewrite wiki links to [[old_name]] with [[new_name]]. We attempt to match the capitalization of the old tag when
  # rewriting it to the new tag, but if we can't determine how the new tag should be capitalized based on some simple
  # heuristics, then we skip rewriting the tag.
  #
  # @param old_name [String] the old wiki name
  # @param new_name [String] the new wiki name
  # @return [DText] The DText with links rewritten.
  def rewrite_wiki_links(old_name, new_name)
    old_name = old_name.downcase.squeeze("_").tr("_", " ").strip
    new_name = new_name.downcase.squeeze("_").tr("_", " ").strip

    # Match `[[name]]` or `[[name|title]]`. Like the DText parser, the name and title can't contain `|`, `]`, or `[[`.
    rewritten_dtext = dtext.gsub(/\[\[((?:[^\[\]|\n]|\[(?!\[))*)(?:\|((?:[^\[\]|\n]|\[(?!\[))*))?\]\]/) do |match|
      name = $1
      title = $2

      # Skip this link if it isn't the tag we're trying to replace.
      normalized_name = name.downcase.tr("_", " ").squeeze(" ").strip
      next match if normalized_name != old_name

      # Strip qualifiers, e.g. `atago (midsummer march) (azur lane)` => `atago`
      unqualified_name = name.tr("_", " ").squeeze(" ").strip.gsub(/( \(.*\))+\z/, "")

      # If old tag was lowercase, e.g. [[ink tank (Splatoon)]], then keep new tag in lowercase.
      if unqualified_name == unqualified_name.downcase
        final_name = new_name
      # If old tag was capitalized, e.g. [[Colored pencil (medium)]], then capitalize new tag.
      elsif unqualified_name == unqualified_name.downcase.capitalize
        final_name = new_name.capitalize
      # If old tag was in titlecase, e.g. [[Hatsune Miku (cosplay)]], then titlecase new tag.
      elsif unqualified_name == unqualified_name.split.map(&:capitalize).join(" ")
        new_base_name, qualifiers = new_name.split(/(?=\()/, 2) # split on first qualifier
        final_name = "#{new_base_name.titleize}#{qualifiers}"
      # If we can't determine how to capitalize the new tag, then keep the old tag.
      # e.g. [[Suzumiya Haruhi no Yuuutsu]] -> [[The Melancholy of Haruhi Suzumiya]]
      else
        next match
      end

      if title.present?
        "[[#{final_name}|#{title}]]"
      # If the new name has a qualifier, then hide the qualifier in the link.
      elsif final_name.match?(/( \(.*\))+\z/)
        "[[#{final_name}|]]"
      else
        "[[#{final_name}]]"
      end
    end

    DText.new(rewritten_dtext)
  end

  # Wrap a DText message in a [quote] block.
  #
  # @param object [String] the object being quoted (a forum post, a comment, etc)
  # @return [String] the quoted DText
  def quote(object)
    stripped_body = strip_blocks("quote")
    "[quote]\n#{object.creator.name} said in #{object.dtext_shortlink}:\n\n#{stripped_body}\n[/quote]\n\n"
  end

  # Remove all [<tag>] blocks from the DText.
  #
  # @param tag [String] the type of block to remove
  # @return [String] the DText output
  def strip_blocks(tag)
    n = 0
    stripped = "".dup
    string = dtext.to_s.dup

    string.gsub!(/\s*\[#{tag}\](?!\])\s*/mi, "\n\n[#{tag}]\n\n")
    string.gsub!(%r{\s*\[/#{tag}\]\s*}mi, "\n\n[/#{tag}]\n\n")
    string.gsub!(/(?:\r?\n){3,}/, "\n\n")
    string.strip!

    string.split(/\n{2}/).each do |block|
      case block
      when "[#{tag}]"
        n += 1

      when "[/#{tag}]"
        n -= 1

      else
        if n == 0
          stripped << "#{block}\n\n"
        end
      end
    end

    stripped.strip
  end

  # Convert HTML to plaintext.
  #
  # @param html [Nokogiri::HTML5::DocumentFragment] the HTML input
  # @param depth [Integer] the current nesting depth (used internally)
  # @param max_depth [Integer] the maximum nesting depth to process
  # @param lines [Integer, nil] if present, stop converting once this many lines have been produced (the output may contain more lines than this)
  # @return [String] the plain text output, or the empty string if the nesting is deeper than max_depth
  def self.html_to_plaintext(html, depth = 0, max_depth: 20, lines: nil)
    return "" if depth > max_depth

    output = +""
    newlines = 0

    html.children.each do |node|
      break if lines && newlines >= lines

      text = case node.name
      when "p", "h1", "h2", "h3", "h4", "h5", "h6"
        "#{html_to_plaintext(node, depth + 1, max_depth:, lines:)}\n\n"
      when "li"
        "* #{html_to_plaintext(node, depth + 1, max_depth:, lines:)}\n"
      when "br"
        "\n"
      when "blockquote"
        html_to_plaintext(node, depth + 1, max_depth:, lines:).strip.gsub(/^/, "> ")
      when "details"
        html_to_plaintext(node.css("> div"), depth + 1, max_depth:, lines:)
      when "emoji"
        ":#{node["data-name"]}:#{"\n\n" if node["data-mode"] == "block"}"
      when "text"
        node.text
      else
        html_to_plaintext(node, depth + 1, max_depth:, lines:)
      end

      output << text
      newlines += text.count("\n")
    end

    output
  end

  # Convert DText formatting to Markdown.
  #
  # @return [String] the Markdown output
  def to_markdown
    html = DText.parse_html(format_text)
    DText.html_to_markdown(html)
  end

  # Convert HTML to Markdown.
  #
  # @param html [Nokogiri::HTML5::DocumentFragment] the HTML input
  # @return [String] the Markdown output
  def self.html_to_markdown(html)
    html.children.map do |node|
      case node.name
      when "div", "blockquote", "table"
        "" # strip [expand], [quote], and [table] tags
      when "br"
        "\n"
      when "text"
        node.text.gsub(/_/, '\_').gsub(/\*/, '\*')
      when "p", "h1", "h2", "h3", "h4", "h5", "h6"
        html_to_markdown(node) + "\n\n"
      else
        html_to_markdown(node)
      end
    end.join
  end

  # Convert a Tiptap rich text document to HTML. Tiptap is a web text editor that saves documents as JSON instead of HTML.
  #
  # @example
  #   DText.tiptap_to_html({ type: "doc", content: [{ type: "paragraph", content: [{ type: "text", text: "foo", marks: [{ type: "bold" }] }] }] })
  #   # => "<p><strong>foo</strong></p>"
  #
  # @param node [Hash, Array, String, nil] The Tiptap document (with indifferent access), or a node inside it.
  # @param depth [Integer] The nesting depth of the current node. Nodes nested deeper than `max_depth` are skipped.
  # @return [String] The HTML output.
  def self.tiptap_to_html(node, depth: 0, max_depth: 100)
    return "" if depth >= max_depth

    case node
    in Array
      node.map { |child| tiptap_to_html(child, depth:, max_depth:) }.join
    in Hash
      children_html = tiptap_to_html(node[:content], depth: depth + 1, max_depth:)
      attrs = node[:attrs].is_a?(Hash) ? node[:attrs] : {}

      case node[:type]
      in "doc"
        html = children_html
      in "text"
        html = CGI.escapeHTML(node[:text].to_s).gsub("\n", "<br>")
      in "paragraph"
        html = "<p>#{children_html}</p>"
      in "hardBreak"
        html = "<br>"
      in "heading"
        level = attrs[:level].to_s.to_i.clamp(1, 6)
        html = "<h#{level}>#{children_html}</h#{level}>"
      in "bulletList"
        html = "<ul>#{children_html}</ul>"
      in "orderedList"
        html = "<ol>#{children_html}</ol>"
      in "listItem"
        html = "<li>#{children_html}</li>"
      in "blockquote"
        html = "<blockquote>#{children_html}</blockquote>"
      in "image"
        image_url = attrs[:src]
        html = (image_url.is_a?(String) && image_url.present?) ? %{<img src="#{CGI.escapeHTML(image_url)}">} : ""
      in "link"
        href = attrs[:href]
        html = (href.is_a?(String) && href.present?) ? %{<a href="#{CGI.escapeHTML(href)}">#{children_html}</a>} : children_html
      else
        html = children_html
      end

      # Apply each type of mark only once, so that repeated marks can't make the output wrap the text thousands of times.
      marks = node[:marks].is_a?(Array) ? node[:marks].grep(Hash).uniq { |mark| mark[:type] } : []

      marks.reduce(html) do |body, mark|
        mark_attrs = mark[:attrs].is_a?(Hash) ? mark[:attrs] : {}

        case mark[:type]
        in "bold"
          "<strong>#{body}</strong>"
        in "italic"
          "<em>#{body}</em>"
        in "underline"
          "<u>#{body}</u>"
        in "strike"
          "<s>#{body}</s>"
        in "code"
          "<code>#{body}</code>"
        in "link"
          href = mark_attrs[:href]
          (href.is_a?(String) && href.present?) ? %{<a href="#{CGI.escapeHTML(href)}">#{body}</a>} : body
        else
          body
        end
      end
    else
      CGI.escapeHTML(node.to_s)
    end
  end

  # Convert plain text to DText.
  #
  # @param text [String] The plain text input.
  # @param options [Hash] The options to pass to DText.escape.
  # @return [String] the DText output.
  def self.from_plaintext(text, **options)
    escape(text.to_s, **options).then { normalize_whitespace(it) }
  end

  # Normalize the whitespace in a piece of DText, and remove any unnecessary whitespace.
  #
  # @param text [String] The DText input.
  # @return [String] The normalized DText output.
  def self.normalize_whitespace(text)
    text.to_s.normalize_whitespace.gsub(/^ +| +$/, "").gsub(/\n{3,}/, "\n\n").squeeze(" ").strip
  end

  # Convert HTML to DText.
  #
  # @param html [Nokogiri::HTML5::DocumentFragment, String] The HTML input.
  # @param base_url [String] The base URL to use for relative URLs.
  # @param inline [Boolean] If true, convert <img> tags to plaintext.
  # @param allowed_shortlinks [Array<String>] The list of shortlinks to allow in the DText (e.g. ["pixiv"] to not escape `pixiv #1234` shortlinks).
  # @return [String] the DText output
  def self.from_html(html, base_url: nil, inline: false, allowed_shortlinks: [], &block)
    html = parse_html(html) if html.is_a?(String)
    dtext = html_to_dtext(html, base_url:, inline:, allowed_shortlinks:, &block)
    dtext.gsub(/^ +| +$/, "").gsub(/\n{3,}/, "\n\n").strip
  rescue DText::Error
    ""
  end

  def self.html_to_dtext(html, base_url: nil, inline: false, allowed_shortlinks: [], depth: 0, ancestors: Hash.new(0), &block)
    return "" if html.nil? || depth > Nokogiri::Gumbo::DEFAULT_MAX_TREE_DEPTH

    tag_name = html.name
    ancestors[tag_name] += 1
    options = { base_url:, inline:, allowed_shortlinks:, depth: depth + 1, ancestors: }

    # Allow caller to rewrite elements before processing them.
    html.children.each(&block) if block.present?

    children = []
    html.children.each do |current|
      # Normalize equivalent elements
      current.name = "b" if current.name == "strong"
      current.name = "i" if current.name == "em"
      current.name = "s" if current.name == "strike"
      current.name = "small" if current.name == "sub"

      # Move <small> outside of links, since [tn] is invalid inside links: <a><small>foo</small></a> -> <small><a>foo</a></small>
      small = current.element_children.first if current.name == "a" && current.element_children.one?
      if small&.name.in?(%w[small sub]) && current.children.all? { |node| node == small || node.blank? }
        small.replace(small.children)
        current = current.wrap("<small></small>").parent
      end

      # Merge adjacent elements of the same type: <b>foo</b><b>bar</b> -> <b>foobar</b>
      if current.name.in?(%w[b i u s small]) && children.last&.name == current.name
        children.last.add_child(current.children)
      else
        children << current
      end
    end

    children.map do |element|
      case element.name
      in "text"
        escape(element.content.normalize_whitespace.gsub(/ *\n+ */, "\n").gsub(/[ \n]+/, " "), allowed_shortlinks:)
      in "br" if %w[a h1 h2 h3 h4 h5 h6].any? { |tag| ancestors[tag] > 0 }
        " "
      in "br" if ancestors["li"] > 0 && element.next.present?
        "[br]"
      in "br"
        "\n"
      in "hr"
        "\n\n[hr]\n\n"
      in ("p" | "ul" | "figure" | "figcaption")
        content = html_to_dtext(element, **options, &block).strip
        "\n\n#{content}\n\n"
      in "ol"
        # DText has no ordered lists, so <ol> items become plain numbered lines. Number the items here, all at once,
        # because having each item count the items before it is quadratic.
        start = element["start"].to_i
        start = 1 if element["start"].blank? || !start.in?(0..10_000) # Ignore huge starts, which would be repeated on every line
        element.element_children.select { it.name == "li" }.each_with_index { |li, i| li["value"] = start + i }

        content = html_to_dtext(element, **options, &block).strip
        "\n\n#{content}\n\n"
      in "blockquote"
        content = html_to_dtext(element, **options, &block).strip
        "\n\n[quote]\n#{content}\n[/quote]\n\n" if content.present?
      in "pre"
        content = html_to_dtext(element, **options, &block)
        "\n\n[code]\n#{content}\n[/code]\n\n" if content.present?
      in "block-spoiler" # fake tag added by source extractors
        content = html_to_dtext(element, **options, &block).strip
        "\n\n[spoiler]\n#{content}\n[/spoiler]\n\n" if content.present?
      in "inline-spoiler" # fake tag added by source extractors
        content = html_to_dtext(element, **options, &block).strip
        "[spoiler]#{content}[/spoiler]" if content.present?
      in "small" unless ancestors["a"] > 0 || ancestors["small"] > 0
        content = html_to_dtext(element, **options, &block)
        "[tn]#{content}[/tn]" if content.present?
      in "b" unless ancestors["b"] > 0
        content = html_to_dtext(element, **options, &block)
        "[b]#{content}[/b]" if content.present?
      in "i" unless ancestors["i"] > 0
        content = html_to_dtext(element, **options, &block)
        "[i]#{content}[/i]" if content.present?
      in "u" unless ancestors["u"] > 0
        content = html_to_dtext(element, **options, &block)
        "[u]#{content}[/u]" if content.present?
      in "s" unless ancestors["s"] > 0
        content = html_to_dtext(element, **options, &block)
        "[s]#{content}[/s]" if content.present?
      in "code" unless ancestors["code"] > 0
        content = html_to_dtext(element, **options, &block)
        "[code]#{content}[/code]" if content.present?
      in "li" if element.parent&.name == "ol"
        content = html_to_dtext(element, **options, &block).squeeze("\n").strip
        "#{element["value"]}. #{content}\n" if content.present?
      in "li"
        content = html_to_dtext(element, **options, &block).squeeze("\n").strip
        list_depth = ancestors["ul"].clamp(1..)
        list = "*" * list_depth
        "#{list} #{content}\n" if content.present?
      in ("h1" | "h2" | "h3" | "h4" | "h5" | "h6")
        hn = element.name
        title = html_to_dtext(element, **options, &block).strip
        "\n\n#{hn}. #{title}\n\n" if title.present?
      in "iframe"
        src = element["src"].to_s
        normalized_url = Danbooru::URL.normalize(src, base_url:) || src

        "\n\n#{build_link(normalized_url)}\n\n" if normalized_url.match?(%r{\Ahttps?://}i)
      in "a"
        title = html_to_dtext(element, **options, inline: true, &block).squeeze(" ")
        url = element["href"].to_s

        normalized_url = Danbooru::URL.normalize(url, base_url:) || url
        normalized_title = Danbooru::URL.normalize(title, base_url:) || title

        # <a href="https://example.com"> </a> -> " "
        # <a href="javascript:alert(1)">text</a> -> "text"
        if title.blank? || !normalized_url.match?(%r{\A(https?://|mailto:)}i)
          title

        # <a href="/relative">text</a> -> "text" (if base_url is not provided)
        elsif normalized_url.starts_with?("/")
          title

        # <a href="mailto:user@gmail.com">user@gmail.com> -> <mailto:user@gmail.com>
        elsif normalized_url.starts_with?("mailto:") && normalized_url.delete_prefix("mailto:") == title
          build_link(normalized_url)

        # <a href="https://example.com">https://example.com</a> -> "<https://example.com>"
        elsif normalized_title == normalized_url
          build_link(normalized_url)

        # <a href="https://example.com">example</a> -> '"example":[https://example.com]'
        else
          build_link(normalized_url, title: title)
        end
      in "img"
        alt_text = element["title"] || element["alt"] || ""
        src = element["src"]

        if inline
          escape(alt_text, allowed_shortlinks:)
        elsif alt_text.present? && src.present?
          "#{build_link(src, title: alt_text)}\n\n"
        else
          ""
        end
      in "details"
        title = element.at("summary")&.text.to_s.strip.tr("\n", " ").delete("]")
        content = html_to_dtext(element, **options, &block).strip

        if title.present? && content.present?
          "[expand=#{title}]\n#{content}\n[/expand]\n\n"
        elsif content.present?
          "[expand]\n#{content}\n[/expand]\n\n"
        end
      in "comment" | "script" | "summary" | "button"
        element.content = nil
      else
        html_to_dtext(element, **options, &block)
      end
    end.join
  ensure
    ancestors[tag_name] -= 1 if tag_name
  end

  # Build a DText link. If the link text is the same as the URL, then format it as `<url>`, otherwise as `"title":[url]`.
  #
  # @param url [String] The URL.
  # @param title [String] The link text.
  # @return [String] The DText link.
  def self.build_link(url, title: url)
    if title == url
      escaped_url = url.gsub("<", "%3C").gsub(">", "%3E")
      "<#{escaped_url}>"
    else
      escaped_title = title.gsub('"', "&quot;")
      escaped_url = url.gsub("[", "%5B").gsub("]", "%5D")
      %{"#{escaped_title}":[#{escaped_url}]}
    end
  end

  # Escape a piece of plain text so that special characters aren't interpreted as DText.
  #
  # @param allowed_shortlinks [Array<String>] The list of shortlinks to allow in the text (e.g. ["pixiv"] to not escape `pixiv #1234` shortlinks).
  def self.escape(text, allowed_shortlinks: [])
    # post #1234 -> post &num;1234
    text.gsub(/(#{Regexp.union(SHORTLINKS).source}) #([a-z0-9]+)/io) { $1.downcase.in?(allowed_shortlinks) ? $& : "#{$1} &num;#{$2}" }
  end

  # Return the first paragraph the search string `needle` occurs in.
  #
  # @param needle [String] the string to search for
  # @return [String] the first paragraph mentioning the search string
  def extract_mention(needle)
    ActionController::Base.helpers.excerpt(strip_blocks("quote").gsub(/\r\n|\r|\n/, "\n"), needle, separator: "\n\n", radius: 1, omission: "\n[...]\n").strip
  end

  # Generate a short plain text excerpt from a DText string. Embedded posts and tag requests are left out, and emoji
  # are left as `:name:`.
  #
  # @param length [Integer] the max length of the output
  # @param lines [Integer] the max number of lines in the output
  # @param separator [String, Regexp, nil] if present, truncate at the last match of this pattern (e.g. a whitespace character) instead of mid-word
  # @return [String] a plain text string
  def excerpt(length: 160, lines: 1, separator: nil)
    # Don't use `format_text` because it looks up every linked record, which the plain text doesn't need.
    plaintext = DText.html_to_plaintext(parsed_html, lines:)

    plaintext.strip.split(/\r\n|\r|\n/).first(lines).join("\n").truncate(length, separator:)
  rescue DText::Error
    ""
  end

  # Check whether the DText takes up more than the given number of lines when rendered. Stops counting once the
  # limit is passed. Table rows count as their tallest cell.
  #
  # @param limit [Integer] the max number of lines
  # @param expanded [Boolean] if true, count the contents of [expand] blocks, otherwise count them as one line
  # @return [Boolean] true if the DText has more lines than the limit
  def more_lines_than?(limit, expanded: false)
    DText.count_lines(parsed_html, limit + 1, expanded:) > limit
  end

  # Count the lines in an HTML node, stopping once `limit` is reached.
  def self.count_lines(node, limit, expanded:)
    count = 0
    catch(:limit) { each_line(node, expanded:) { throw :limit if (count += 1) >= limit } }
    count
  end

  # Remove everything in the HTML node past the given number of lines. Counts lines the same way as `each_line`.
  #
  # @param node [Nokogiri::XML::Node] the node to truncate in place
  # @param limit [Integer] the number of lines to keep
  # @param expanded [Boolean] if true, count the contents of [expand] blocks, otherwise count them as one line
  def self.truncate_lines!(node, limit, expanded:)
    overflowed = false

    node.children.to_a.each do |child|
      next child.remove if overflowed

      lines = count_lines(child, limit + 1, expanded:)
      next limit -= lines if lines <= limit

      overflowed = true

      case child.name
      when "tr", "br", "hr"
        child.remove
      when "pre", "p", "li", "h1", "h2", "h3", "h4", "h5", "h6", "td", "th", "details"
        if limit == 0
          child.remove
        elsif child.name == "pre"
          child.content = child.text.lines.first(limit).join.chomp
        else
          truncate_lines!(child, limit - 1, expanded:)
        end
      else
        truncate_lines!(child, limit, expanded:)
        child.remove if child.children.empty?
      end
    end
  end

  # Yield once for each rendered line in the HTML node.
  def self.each_line(node, expanded:, &block)
    case node.name
    when "details"
      yield
      each_element_child(node) { |child| each_line(child, expanded:, &block) } if expanded
    when "hr", "br"
      yield
    when "pre"
      (node.text.count("\n") + 1).times(&block)
    when "p", "li", "h1", "h2", "h3", "h4", "h5", "h6", "td", "th"
      yield
      each_element_child(node) { |child| each_line(child, expanded:, &block) }
    when "tr"
      height = node.element_children.map { |cell| count_lines(cell, Float::INFINITY, expanded:) }.max || 1
      height.times(&block)
    else
      each_element_child(node) { |child| each_line(child, expanded:, &block) }
    end
  end

  # Like `node.element_children.each`, but without building the whole list first, so counting can stop early in
  # nodes with thousands of children.
  def self.each_element_child(node)
    child = node.first_element_child
    while child
      yield child
      child = child.next_element
    end
  end

  # Return everything up to the first header, and the first visible SFW media embed in this DText. Used for tag tooltips.
  #
  # @param current_user [User] The user viewing the DText.
  # @return [Hash] a hash with :excerpt (an HTML-safe string, or nil) and :embed (the first media embed from a post rated
  #   general or sensitive, as a Nokogiri node without its caption, or nil)
  def tooltip_excerpt(current_user:)
    references = DText.preprocess([dtext])
    fragment = DText.parse_html(format_text(references:, current_user:, static: true))

    leading_nodes = fragment.element_children.take_while { |node| !node.name.match?(/\Ah[1-6]\z/) }
    excerpt_nodes = leading_nodes.reject { |node| node.classes.include?("dtext-media-embed") || node.at_css(".dtext-media-embed") }

    embed = fragment.css(".dtext-media-embed").find do |node|
      id = node["data-id"].to_i
      post = (node["data-type"] == "post") ? references[:posts][id] : references[:media_assets][id]&.post
      node.at_css("img") && post.present? && !post.is_nsfw?
    end
    embed&.at_css(".media-embed-caption")&.remove

    { excerpt: excerpt_nodes.map(&:to_html).join.presence&.html_safe, embed: }
  end

  # Parse a string of HTML to a document object.
  # @param html [String]
  # @param max_tree_depth [Integer] The max depth of the HTML tree, or -1 for no limit.
  # @return [Nokogiri::HTML5::DocumentFragment]
  # @raise [DText::Error] If the HTML is nested more deeply than `max_tree_depth`, or an element has too many attributes.
  def self.parse_html(html, max_tree_depth: 400)
    Nokogiri::HTML5.fragment(html, max_tree_depth:)
  rescue ArgumentError => e
    case e.message
    when /Document tree depth limit exceeded/
      raise Error, "HTML is nested too deeply (max depth: #{max_tree_depth})"
    when /Attributes per element limit exceeded/
      raise Error, "HTML element has too many attributes"
    else
      raise
    end
  end

  # @param dtext [String] The DText input.
  # @return [String] The HTML-formatted DText output.
  def self.format_inline(dtext)
    DText.new(dtext, inline: true).format_text
  end

  def to_s
    dtext
  end
end
