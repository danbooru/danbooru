# frozen_string_literal: true

class Tag < ApplicationRecord
  include Versionable

  # Tags that are permitted to have unbalanced parentheses, as a special exception to the normal rule that parentheses in tags must be balanced.
  PERMITTED_UNBALANCED_TAGS = %w[:) :( ;) ;( >:) >:(]

  # The maximum amount of posts for this tag to be considered a small tag. Mostly relevant to BUR approval permissions
  SMALL_TAG_THRESHOLD = 200

  attr_accessor :updater, :skip_name_validation, :is_bulk_update_request

  attribute :id, :id
  attribute :category, default: -> { Tag.categories.general }

  has_one :wiki_page, foreign_key: "title", primary_key: "name"
  has_one :artist, foreign_key: "name", primary_key: "name"
  has_one :antecedent_alias, -> { active }, class_name: "TagAlias", foreign_key: "antecedent_name", primary_key: "name"
  has_one :aliased_tag, through: :antecedent_alias, source: :consequent_tag
  has_many :consequent_aliases, -> { active }, class_name: "TagAlias", foreign_key: "consequent_name", primary_key: "name"
  has_many :antecedent_implications, -> { active }, class_name: "TagImplication", foreign_key: "antecedent_name", primary_key: "name"
  has_many :consequent_implications, -> { active }, class_name: "TagImplication", foreign_key: "consequent_name", primary_key: "name"
  has_many :dtext_links, foreign_key: :link_target, primary_key: :name
  has_many :reactions, as: :model, dependent: :destroy
  has_many :ai_tags

  validates :name, tag_name: true, on: :create, unless: :skip_name_validation
  validates :name, uniqueness: true, on: :create
  validates :name, tag_name: true, on: :name
  validates :category, inclusion: { in: TagCategory.category_ids }
  validates :category, numericality: { only_integer: true, allow_nil: true }, if: :category_changed? # "abc" is cast to 0, and "1abc" to 1
  validates :is_deprecated, boolean: true
  validate :validate_category, if: -> { new_record? ? category != Tag.categories.general : category_changed? }

  before_create :create_character_tag_for_cosplay_tag, if: :is_cosplay_tag?
  after_save :update_tag_alias_categories, if: -> { previously_new_record? ? category != Tag.categories.general : saved_change_to_category? }
  after_save_commit :update_category_cache, if: :saved_change_to_category?
  after_save_commit :update_tag_category_post_counts_later, if: :saved_change_to_category?

  versionable :name, :category, :is_deprecated, merge_window: nil, delay_first_version: true

  scope :empty, -> { where("tags.post_count <= 0") }
  scope :nonempty, -> { where("tags.post_count > 0") }
  scope :deprecated, -> { where(is_deprecated: true) }
  scope :undeprecated, -> { where(is_deprecated: false) }

  class CategoryMapping
    TagCategory.reverse_mapping.each do |value, category|
      define_method(category) do
        value
      end
    end

    def regexp
      @regexp ||= Regexp.compile(TagCategory.mapping.keys.sort_by { |x| -x.size }.join("|"))
    end

    def value_for(string)
      norm_string = string.to_s.downcase
      if norm_string =~ /\A#{TagCategory.category_ids_regex}\z/
        norm_string.to_i
      else
        TagCategory.mapping[string.to_s.downcase]
      end
    end
  end

  concerning :CountMethods do
    class_methods do
      # Lock the tags first in alphabetical order to avoid deadlocks under concurrent updates.
      #
      # https://stackoverflow.com/questions/44660368/postgres-update-with-order-by-how-to-do-it
      # https://www.postgresql.org/message-id/flat/freemail.20070030161126.43285%40fm10.freemail.hu
      # https://www.postgresql.org/message-id/flat/CAKOSWNkb3Zy_YFQzwyRw3MRrU10LrMj04%2BHdByfQu6M1S5B7mg%40mail.gmail.com#9dc514507357472bdf22d3109d9c7957
      def increment_post_counts(tag_names)
        Tag.where(name: tag_names).order(:name).lock("FOR UPDATE").pluck(1)
        Tag.where(name: tag_names).update_all("post_count = post_count + 1")
      end

      def decrement_post_counts(tag_names)
        Tag.where(name: tag_names).order(:name).lock("FOR UPDATE").pluck(1)
        Tag.where(name: tag_names).update_all("post_count = post_count - 1")
      end

      # fix tags where the post count is non-zero but the tag isn't present on any posts.
      def regenerate_nonexistent_post_counts!
        Tag.find_by_sql(<<~SQL.squish)
          UPDATE tags
          SET post_count = 0
          WHERE
            post_count != 0
            AND name NOT IN (
              SELECT DISTINCT tag
              FROM posts, unnest(string_to_array(tag_string, ' ')) AS tag
              GROUP BY tag
            )
          RETURNING tags.*
        SQL
      end

      # fix tags where the stored post count doesn't match the true post count.
      def regenerate_incorrect_post_counts!
        Tag.find_by_sql(<<~SQL.squish)
          UPDATE tags
          SET post_count = true_count
          FROM (
            SELECT tag, COUNT(*) AS true_count
            FROM posts, unnest(string_to_array(tag_string, ' ')) AS tag
            GROUP BY tag
          ) true_counts
          WHERE
            tags.name = tag AND tags.post_count != true_count
          RETURNING tags.*
        SQL
      end

      def regenerate_post_counts!
        tags = [] #: Array[Tag]
        tags += regenerate_incorrect_post_counts!
        tags += regenerate_nonexistent_post_counts!
        tags
      end
    end

    def empty?
      post_count <= 0
    end
  end

  concerning :CategoryMethods do
    class_methods do
      def categories
        @categories ||= CategoryMapping.new
      end

      def categories_for(tag_names)
        Cache.get_multi(Array(tag_names), "tag-category", 3.hours) do |names|
          categories = Tag.where(name: names).pluck(:name, :category).to_h
          names.index_with { |name| categories.fetch(name, 0) }
        end
      end
    end

    # define artist?, general?, character?, copyright?, meta?
    TagCategory.categories.each do |category_name|
      define_method("#{category_name}?") do
        category == Tag.categories.send(category_name)
      end
    end

    def category_name
      TagCategory.reverse_mapping[category].capitalize
    end

    def update_tag_category_post_counts_later
      return if empty?

      # BURs already take place in a background job, so we don't need to spawn another one.
      if is_bulk_update_request
        update_tag_category_post_counts
      else
        UpdateTagCategoryPostCountsJob.perform_later(self)
      end
    end

    # Update the tag_count_{category} columns on each post with this tag.
    def update_tag_category_post_counts
      posts.parallel_find_each do |post|
        post.with_lock do
          post.save! # Saving the post will automatically update the counts via update_tag_category_counts
        end
      end
    end

    def update_category_cache
      Cache.put("tag-category:#{Cache.hash(name)}", category, 3.hours)
    end

    # When a tag's category is changed, also change the categories of any aliases pointing to it.
    def update_tag_alias_categories
      consequent_aliases.each do |tag_alias|
        if tag_alias.antecedent_tag.category != category
          tag_alias.antecedent_tag.update!(category: category, updater: updater)
        end
      end
    end

    def validate_category
      if category != Tag.categories.artist && artist.present?
        errors.add(:base, "Artist tags must be in the Artist category")
      end

      if is_aliased? && category != aliased_tag.category
        errors.add(:base, "Can't change the category of an aliased tag")
      end
    end
  end

  concerning :NameMethods do
    def name=(name)
      super
      self.words = Tag.parse_words(name.to_s)
    end

    def pretty_name
      name.tr("_", " ")
    end

    # The tag name with proper capitalization.
    def proper_name #: String
      if category.in?([Tag.categories.character, Tag.categories.copyright])
        pretty_name.startcase
      else
        pretty_name
      end
    end

    def unqualified_name
      name.gsub(/_\(.*\)\z/, "").tr("_", " ")
    end

    class_methods do
      def normalize_name(name)
        name.to_s.downcase.strip.tr(" ", "_").to_s
      end

      def create_for_list(names)
        names.map { |x| find_or_create_by_name(x).name }
      end

      def find_or_create_by_name(name, category: nil, current_user: nil, **options)
        cat_id = categories.value_for(category) || 0
        tag = Tag.find_by(name: normalize_name(name))

        if tag.nil?
          tag = Tag.new(name: normalize_name(name), category: cat_id, **options)
          saved = tag.save_if_unique(:name)
          tag = Tag.find_by!(name: normalize_name(name)) if !saved && tag.errors.of_kind?(:name, :taken)
        end

        if category.present? && current_user.present? && cat_id != tag.category && Pundit.policy!(current_user, tag).can_change_category?
          tag.update(category: cat_id, updater: current_user, **options)
        end

        tag
      end

      # Translate tags from other sites to Danbooru tags, by wiki other names, or else by tag name if the tag isn't
      # empty. Aliases are applied in both cases.
      #
      # @rbs names: Array[String] -- The tags from the other site.
      # @rbs return: Hash[String, Array[Tag]] -- A hash mapping each name to its translated tags.
      def translate(names)
        names = names.compact_blank.uniq
        return {} if names.empty?

        wiki_titles = WikiPage.titles_for_other_names(names)
        tag_names = names.index_with { normalize_name(it) }
        aliases = TagAlias.aliases_for((wiki_titles.values.flatten + tag_names.values).uniq)
        tags = where(name: (wiki_titles.values.flatten + tag_names.values).map { aliases.fetch(it, it) }).index_by(&:name)
        find_tag = ->(name) { tags[aliases.fetch(name, name)] }

        names.index_with do |name|
          wiki_tags = wiki_titles[name].filter_map(&find_tag).uniq
          wiki_tags.presence || [find_tag.call(tag_names[name])].compact.select { it.post_count > 0 }
        end
      end
    end
  end

  concerning :WordMethods do
    # Characters that delimit words in tags.
    WORD_DELIMITERS = " _+:;!./()-"
    WORD_DELIMITER_REGEX = /([#{WORD_DELIMITERS}]+[^a-zA-Z0-9]*|[^a-zA-Z0-9]*[#{WORD_DELIMITERS}]+|\A[^[a-zA-Z0-9]]+|[^[a-zA-Z0-9]]+\z)/

    class_methods do
      # Split the tag at word boundaries.
      #
      # Tag.split_words("jeanne_d'arc_alter_(fate)") => ["jeanne", "_", "d'arc", "_", "alter", "_(", "fate", ")"]
      # Tag.split_words(%q{don't_say_"lazy"}) => ["don't", "_", "say", '_"', "lazy", '"']
      # Tag.split_words("jack-o'-lantern") => ["jack", "-", "o", "'-", "lantern"]
      # Tag.split_words("<o>_<o>") => ["<o>_<o>"]
      def split_words(name)
        return [name] if !parsable_into_words?(name)

        name.split(WORD_DELIMITER_REGEX).reject(&:empty?)
      end

      # Parse the tag into plain words, removing punctuation and delimiters.
      #
      # Tag.parse_words("jeanne_d'arc_alter_(fate)") => ["jeanne", "d'arc", "alter", "fate"]
      # Tag.parse_words(%q{don't_say_"lazy"}) => ["don't", "say", "lazy"]
      # Tag.parse_words("jack-o'-lantern") => ["jack", "o", "lantern"]
      # Tag.parse_words("<o>_<o>") => ["<o>_<o>"]
      def parse_words(name)
        return [name] if !parsable_into_words?(name)

        split_words(name).map do |word|
          word.remove(/\A[^a-zA-Z0-9]+|[^a-zA-Z0-9]+\z/)
        end.compact_blank
      end

      # True if the tag can be parsed into words (it contains at least 2 contiguous letters or numbers).
      #
      # Tag.parsable_into_words?("k-on!") => true
      # Tag.parsable_into_words?("<o>_<o>") => false
      # Tag.parsable_into_words?("m.u.g.e.n") => false
      def parsable_into_words?(name)
        name.match?(/[a-zA-Z0-9]{2}/)
      end

      # True if the `string` contains all the words in the `query`.
      #
      # Tag.includes_all_words?("holding_hands", ["hand*", "hold*"]) => true
      def includes_all_words?(string, query)
        words = parse_words(string)
        query.all? { |pattern| words.any? { |word| word.ilike?(pattern) } }
      end

      # Parse a string into a query for performing a word-based search.
      #
      # Tag.parse_query("holding_hand") => ["holding", "hand*"]
      # Tag.parse_query("looking_at_") => ["looking", "at"]
      def parse_query(string)
        query = parse_words(string)
        query[-1] += "*" unless string.match?(/[#{WORD_DELIMITERS}]\z/o)
        query
      end
    end
  end

  module SearchMethods
    def autocorrect_matches(name)
      fuzzy_name_matches(name).order_similarity(name)
    end

    # ref: https://www.postgresql.org/docs/current/static/pgtrgm.html#idm46428634524336
    def order_similarity(name)
      order(Arel.sql("levenshtein(left(tags.name, 255), ?), tags.post_count DESC, tags.name ASC", name))
    end

    # ref: https://www.postgresql.org/docs/current/static/pgtrgm.html#idm46428634524336
    def fuzzy_name_matches(name)
      return none if name.size > 255 # levenshtein() raises an error on longer strings

      max_distance = [name.size / 4, 3].max.floor.to_i
      where("tags.name % ?", name).where("levenshtein(left(name, 255), ?) < ?", name, max_distance)
    end

    def name_matches(name)
      where_like(:name, normalize_name(name))
    end

    def alias_matches(name)
      where(name: TagAlias.active.where_like(:antecedent_name, normalize_name(name)).select(:consequent_name))
    end

    def name_or_alias_matches(name)
      name = normalize_name(name)

      if name.include?("*")
        name_matches(name).or(alias_matches(name))
      else
        # Look up the alias first. With `name = ? OR name IN (subquery)`, Postgres scans the whole tags table.
        where(name: [name, *TagAlias.active.where(antecedent_name: name).pluck(:consequent_name)]) # rubocop:disable Rails/PluckInWhere
      end
    end

    def wildcard_matches(tag)
      nonempty.name_matches(tag).order(post_count: :desc, name: :asc)
    end

    def abbreviation_matches(abbrev)
      abbrev = abbrev.downcase.delete_prefix("/")
      return none if abbrev !~ /\A[a-z0-9*]*\z/

      where_like(Arel.sql("array_initials(words)"), abbrev)
    end

    def named_or_aliased_in_order(names)
      names = names.map { |name| Tag.normalize_name(name) }
      names = TagAlias.to_aliased(names)
      where(name: names).to_a.in_order_of(:name, names)
    end

    # Find a tag by ID, or by name. Tags with numeric names are found by prefixing the name with `~` (e.g. `~2000`).
    #
    # @rbs id: String -- The tag's ID (`1234`), name (`fate/stay_night`), or `~` followed by its name (`~2000`).
    # @rbs return: Tag
    # @raise [ActiveRecord::RecordNotFound] if the tag doesn't exist.
    def find_by_id_or_name!(id)
      (id =~ /\A\d+\z/) ? find(id) : find_by_name!(normalize_name(id.delete_prefix("~")))
    end

    def find_by_name_or_alias(name)
      find_by_name(TagAlias.to_aliased(normalize_name(name)))
    end

    def find_by_abbreviation(abbrev)
      abbreviation_matches(abbrev.escape_wildcards).order(post_count: :desc).first
    end

    def search(params, current_user)
      q = search_attributes(params, current_user: current_user)
      parsed = parse_search_params!(params, fuzzy_name_matches: :string, name_matches: :string, name_or_alias_matches: :string, name_normalize: [:string, { split: "," }], is_empty: :boolean, hide_empty: :boolean)

      if parsed[:fuzzy_name_matches]
        q = q.fuzzy_name_matches(parsed[:fuzzy_name_matches])
      end

      if parsed[:name_matches]
        q = q.name_matches(parsed[:name_matches])
      end

      if parsed[:name_normalize]
        q = q.where("tags.name": parsed[:name_normalize].map { normalize_name(it) })
      end

      if parsed[:name_or_alias_matches]
        q = q.name_or_alias_matches(parsed[:name_or_alias_matches])
      end

      if parsed[:is_empty] == true
        q = q.empty
      elsif parsed[:is_empty] == false
        q = q.nonempty
      end

      if parsed[:hide_empty] == true
        q = q.nonempty
      end

      case params[:order]
      when "name"
        q = q.order(name: :asc)
      when "date"
        q = q.order(id: :desc)
      when "count"
        q = q.order(post_count: :desc, id: :desc)
      when "similarity"
        q = q.order_similarity(parsed[:fuzzy_name_matches]) if parsed[:fuzzy_name_matches]
      else
        q = q.apply_default_order(params)
      end

      q
    end
  end

  def self.automatic_tags_for(names)
    tags = [] #: Array[String]
    tags += names.grep(/\A(.+)_\(cosplay\)\z/i) { $1 }
    tags << "cosplay" if names.any?(/_\(cosplay\)\z/i)
    tags << "school_uniform" if names.any?(/_school_uniform\z/i)
    tags << "meme" if names.any?(/_\(meme\)\z/i)
    tags.uniq
  end

  concerning :CosplayTagMethods do
    def create_character_tag_for_cosplay_tag
      character_name = name.delete_suffix("_(cosplay)")
      Tag.find_or_create_by_name(character_name, category: "character", current_user: CurrentUser.user)
    end

    def is_cosplay_tag?
      name.end_with?("_(cosplay)")
    end
  end

  def posts
    Post.raw_tag_match(name)
  end

  def abbreviation
    words.map(&:first).join
  end

  def tag_alias_for_pattern(pattern)
    pattern = Tag.normalize_name(pattern)
    return nil if pattern.blank? || name.ilike?(pattern)

    aliases = consequent_aliases.select { |tag_alias| tag_alias.antecedent_name.ilike?(pattern) }
    aliases.min_by { |tag_alias| [tag_alias.antecedent_name.size, tag_alias.antecedent_name] }
  end

  # Find the shortest alias matching all the words in the query, if the tag's own name doesn't match.
  #
  # @param query [Array<String>] The words to match, from `Tag.parse_query`.
  # @return [TagAlias, nil] The matching alias, or nil if the tag's name matches or none of its aliases do.
  def tag_alias_for_words(query)
    return nil if consequent_aliases.empty? || Tag.includes_all_words?(name, query)

    aliases = consequent_aliases.select { |tag_alias| Tag.includes_all_words?(tag_alias.antecedent_name, query) }
    aliases.min_by { |tag_alias| [tag_alias.antecedent_name.size, tag_alias.antecedent_name] }
  end

  def to_aliased_tag
    is_aliased? ? aliased_tag : self
  end

  def is_aliased?
    aliased_tag.present?
  end

  def metatag?
    metatag, colon = name.partition(":")
    colon.present? && metatag.downcase(:ascii).in?(PostQueryBuilder::METATAGS)
  end

  def rating?
    name.match?(/\Arating:[#{Post::RATINGS.keys.join}]\z/o)
  end

  def is_small_tag?
    post_count <= SMALL_TAG_THRESHOLD
  end

  def self.model_restriction
    where(post_count: 1..)
  end

  def self.available_includes
    [:wiki_page, :artist, :antecedent_alias, :aliased_tag, :consequent_aliases, :antecedent_implications, :consequent_implications, :dtext_links]
  end

  extend SearchMethods
end
