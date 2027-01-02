# frozen_string_literal: true

# A PostEdit represents a tag edit being performed on a post. It contains most
# of the logic for performing a tag edit, including methods for parsing the tag
# string into tags and metatags, methods for determining which tags were added
# or removed by the edit, and methods for calculating the final list of tags.
class PostEdit
  extend Memoist

  Tag = Struct.new(:name, :negated, keyword_init: true) do
    def to_s
      negated ? "-#{name}" : name
    end
  end

  Metatag = Struct.new(:name, :value, keyword_init: true) do
    def category
      TagCategory.mapping[name]
    end

    # The metatag as it would be written in a tag edit. The value is quoted if it wouldn't be parsed the same without quotes.
    def to_s
      quoted = value.match?(/[[:space:]]|\A["']|\\\z/)
      quoted ? %{#{name}:"#{value.gsub(/["\\]/) { |char| "\\#{char}" }}"} : "#{name}:#{value}"
    end
  end

  # Metatags that change the tag's category: `art:bkub`, `char:chen`, `copy:touhou`, `gen:1girl`, `meta:animated`.
  CATEGORIZATION_METATAGS = TagCategory.mapping.keys

  # Pre-metatags affect the post itself, so they must be applied before the post is saved.
  PRE_METATAGS = %w[parent -parent rating source status] + CATEGORIZATION_METATAGS

  # Post-metatags rely on the post's ID, so they must be applied after the post is saved to ensure the ID has been created.
  POST_METATAGS = %w[newpool newfavgroup pool -pool favgroup -favgroup fav -fav child -child upvote downvote -upvote -downvote disapproved status -status]

  METATAGS = PRE_METATAGS + POST_METATAGS

  # Matches a metatag name, like `rating:` or `-pool:`, with an optional leading '-'. Don't use /i, because that matches Unicode characters.
  METATAG_NAME_REGEX = /-?[a-zA-Z0-9_]+:/

  private attr_reader :post, :current_tag_names, :old_tag_names, :new_tag_string, :parser
  private delegate :accept, :expect, :error, :skip, :zero_or_more, :one_of, to: :parser

  # @rbs post: Post -- The post being edited.
  # @rbs current_tag_string: String -- The space-separated list of tags currently on the post.
  # @rbs old_tag_string: String -- The space-separated list of tags the user saw before the edit.
  # @rbs new_tag_string: String -- The space-separated list of tags after the edit.
  def initialize(post, current_tag_string, old_tag_string, new_tag_string)
    @post = post
    @current_tag_names = current_tag_string.to_s.split
    @old_tag_names = old_tag_string.to_s.split
    @new_tag_string = new_tag_string.to_s.gsub(/[[:space:]]/, " ")
    @parser = StringParser.new(@new_tag_string)
  end

  concerning :HelperMethods do
    # The final list of tags on the post after the edit.
    def tag_names #: Array[String]
      tag_names = current_tag_names + effective_added_tag_names - user_removed_tag_names
      tag_names = post.add_automatic_tags(tag_names)
      tag_names += ::Tag.automatic_tags_for(tag_names)
      tag_names += TagImplication.tags_implied_by(tag_names).map(&:name)
      tag_names.uniq.sort
    end

    # The edited tag string with pool names replaced by pool IDs, like `foo newpool:bar` => `foo newpool:123`. Pools that
    # don't exist are left as they are.
    def normalized_tag_string #: String
      terms.map do |term|
        case term
        in Metatag[name: "pool" | "-pool" | "newpool" => name, value:]
          pool = Pool.find_by_name(value)
          pool.present? ? Metatag.new(name: name, value: pool.id.to_s) : term
        else
          term
        end
      end.join(" ")
    end

    # The list of tags in the edited tag string, including regular tags and tags with a category prefix (e.g. `artist:bkub`)
    def new_tag_names #: Array[String]
      tag_terms.reject(&:negated).map(&:name) + tag_categorization_terms.map(&:value)
    end

    # The list of tags in the edited tag string. Includes negated and non-negated tags, but not tags with a category prefix.
    def tag_terms #: Array[Tag]
      terms.grep(Tag)
    end

    # The list of metatags in the edited tag string.
    def metatag_terms #: Array[Metatag]
      terms.grep(Metatag)
    end

    # The list of pre-save metatags in the edit (metatags that are applied before the post is saved).
    def pre_metatag_terms #: Array[Metatag]
      metatag_terms.select { |term| term.name.in?(PRE_METATAGS) }
    end

    # The list of post-save metatags in the edit (metatags that are applied after the post is saved).
    def post_metatag_terms #: Array[Metatag]
      metatag_terms.select { |term| term.name.in?(POST_METATAGS) }
    end

    # The list of tags with a category prefix (e.g. `artist:bkub`).
    def tag_categorization_terms #: Array[Metatag]
      metatag_terms.select { |term| term.name.in?(TagCategory.categories) }
    end

    # The single tag categorization term (e.g. `artist:bkub`) if the edit consists solely of one with a non-empty tag name.
    def single_categorization_term #: Metatag?
      term = tag_categorization_terms.first
      term if terms.one? && term&.value.present?
    end

    # True if the edit adds a single tag, like `tag` or `char:tag`, but not `-tag`, `tag1 tag2`, or `rating:g`.
    def adds_single_tag? #: bool
      tag_name = single_categorization_term&.value || @new_tag_string
      # Aliases don't change whether it's a single tag. Skip them to avoid an alias lookup query for each BUR on the BUR index.
      PostQuery.normalize(tag_name, apply_aliases: false).is_simple_tag?
    end

    # @rbs tags: Array[Tag]? -- Preloaded tags to look up instead of querying the database.
    # @rbs return: bool -- True if the edit changes the category of a large tag, like `char:large_tag` when `large_tag`
    #   is a general tag.
    def changes_large_tag_category?(tags: nil)
      term = single_categorization_term
      return false if term.nil?

      tag_name = ::Tag.normalize_name(term.value)
      tag = tags.present? ? tags.find { |tag| tag.name == tag_name } : ::Tag.find_by_name(tag_name)
      tag.present? && !tag.is_small_tag? && tag.category != term.category
    end

    # The list of tags actually added by the user, excluding invalid or deprecated tags.
    def effective_added_tag_names #: Array[String]
      user_added_tag_names - invalid_added_tags.map(&:name) - deprecated_added_tag_names
    end

    # The list of tags the user is trying to add. Includes tags that won't actually be added, such as invalid or
    # deprecated tags. Does not include tags not explicitly added by the user, such as implied or automatic tags.
    def user_added_tag_names #: Array[String]
      TagAlias.to_aliased(new_tag_names - old_tag_names - user_removed_tag_names).uniq.sort
    end

    # The list of tags the user is trying to remove. Includes tags that won't actually be removed, such as implied tags,
    # automatic tags, and nonexistent tags.
    def user_removed_tag_names #: Array[String]
      (explicit_removed_tag_names + implicit_removed_tag_names).uniq.sort
    end

    # The list of tags explicitly removed using the '-' operator (e.g. `-tagme`).
    def explicit_removed_tag_names #: Array[String]
      TagAlias.to_aliased(tag_terms.select(&:negated).map(&:name))
    end

    # The list of tags implicitly removed by being deleted from the tag string (e.g. `1girl tagme` => `1girl`)
    def implicit_removed_tag_names #: Array[String]
      old_tag_names - new_tag_names
    end

    # The list of user-added tags that have invalid names.
    def invalid_added_tags #: Array[Tag]
      user_added_tag_names.map { |name| ::Tag.new(name: name) }.select { |tag| tag.invalid?(:name) }
    end

    # The list of user-added tags that are deprecated.
    def deprecated_added_tag_names #: Array[String]
      ::Tag.deprecated.where(name: user_added_tag_names).map(&:name)
    end

    # Metatags in the edit that aren't valid edit metatags (e.g. `score:5`, `-rating:s`, `-newpool:foo`).
    def invalid_metatags #: Array[String]
      tag_terms.filter_map do |tag|
        prefix, colon, value = tag.name.partition(":")
        next unless colon.present? && (prefix.in?(METATAGS) || prefix.in?(PostQueryBuilder::METATAGS))

        name = tag.negated ? "-#{prefix}" : prefix
        name unless name.in?(METATAGS) && value.start_with?('"', "'")
      end.uniq
    end

    # The `parent:` and `-parent:` metatags that aren't post IDs. `parent:none` and empty values are allowed.
    def invalid_parent_metatags #: Array[Metatag]
      metatag_terms.select do |term|
        term.name.in?(%w[parent -parent]) && term.value.present? && !term.value.match?(/\A\d+\z/) && term.to_s != "parent:none"
      end
    end

    # Valid edit metatags in the edit that failed to parse because of an unclosed quote (e.g. `pool:"foo`).
    def unclosed_metatags #: Array[String]
      tag_terms.filter_map do |tag|
        prefix, colon, value = tag.name.partition(":")
        next unless colon.present? && value.start_with?('"', "'")

        name = tag.negated ? "-#{prefix}" : prefix
        name if name.in?(METATAGS)
      end.uniq
    end
  end

  concerning :ParserMethods do
    # The list of tags and metatags in the edit.
    def terms #: Array[Tag | Metatag]
      zero_or_more { skip(/[[:space:]]+/); term }
    end

    private def term
      one_of([method(:metatag), method(:tag)])
    end

    # Matches anything that isn't a valid metatag, so that a bad term never stops the rest of the tags from being parsed.
    private def tag
      negated = accept(/-(?=[^[:space:]])/).present? # Extract a leading `-` if followed by non-spaces
      name = expect(/[^[:space:]]+/)
      category, rest = name.split(":", 2)
      name = rest if negated && rest.present? && category.downcase(:ascii).in?(CATEGORIZATION_METATAGS) # `-char:chen` is the same as `-chen`

      Tag.new(name: name.downcase, negated: negated)
    end

    private def metatag
      name = expect(METATAG_NAME_REGEX).delete_suffix(":").downcase
      error { "Unknown metatag: #{name}" } unless name.in?(METATAGS)
      value = quoted_string

      name = TagCategory.reverse_mapping.fetch(TagCategory.mapping[name], name) # 'art:bkub' => 'artist:bkub'
      value = value.downcase unless name.in?(["newpool", "newfavgroup", "source"])
      value = value.gsub(/[[:space:]]/, "_") unless name == "source"

      Metatag.new(name: name, value: value)
    end

    private def quoted_string
      if accept('"')
        string = expect(/([^"\\]|\\.)*/).gsub(/\\(["\\])/, '\1') # handle backslash escaped quotes and backslashes
        expect('"')
        string
      elsif accept("'")
        string = expect(/([^'\\]|\\.)*/).gsub(/\\(['\\])/, '\1') # handle backslash escaped quotes and backslashes
        expect("'")
        string
      else
        expect(/(\\[[:space:]]|[^[:space:]])*/).gsub(/\\[[:space:]]/, " ") # handle backslash escaped spaces
      end
    end
  end

  memoize :tag_names, :new_tag_names, :user_added_tag_names, :user_removed_tag_names, :invalid_added_tags, :deprecated_added_tag_names, :invalid_metatags, :unclosed_metatags, :terms, :tag_terms, :metatag_terms
end
