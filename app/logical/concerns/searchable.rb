# frozen_string_literal: true

module Searchable
  extend ActiveSupport::Concern

  # Raised when a search param has an invalid value, e.g. `search[is_deleted]=abc` or `search[name][x]=1`.
  class SearchError < StandardError; end

  # Helpers for English full-text searches (`websearch_to_tsquery`), used by `where_tsvector_matches`.
  module FullTextSearch
    # From Postgres's `tsearch_data/english.stop`. Recheck when upgrading Postgres to a new major version.
    STOPWORDS = %w[
      i me my myself we our ours ourselves you your yours yourself yourselves he him his himself she her hers herself
      it its itself they them their theirs themselves what which who whom this that these those am is are was were be
      been being have has had having do does did doing a an the and but if or because as until while of at by for with
      about against between into through during before after above below to from up down in out on off over under
      again further then once here there when where why how all any both each few more most other some such no nor not
      only own same so than too very s t can will just don should now
    ].to_set.freeze

    # True if Postgres would remove every word, leaving an empty search that matches nothing.
    #
    # @example
    #   stopwords_only?("don't") # => true
    #   stopwords_only?("the 2") # => false
    #
    #: (String query) -> bool
    def self.stopwords_only?(query)
      tokens = tokenize(query)
      tokens.present? && tokens.all? { |token| stopword?(token) }
    end

    # Split on whitespace, apostrophes, and quotes only, so words with other characters never count as stopwords.
    #
    # @example
    #   tokenize(%q{I don't "a-the" 3rd}) # => ["I", "don", "t", "a-the", "3rd"]
    #
    #: (String query) -> Array[String]
    def self.tokenize(query)
      query.to_s.split(/['’"[:space:]]+/).compact_blank
    end

    #: (String word) -> bool
    def self.stopword?(word)
      STOPWORDS.include?(word.downcase(:ascii))
    end
  end

  # The maximum number of items in a list search param, like `search[name_comma]=a,b,c` or `search[name][]=a`. Postgres
  # stops using indexes for long lists, which makes the search slow.
  MAX_SEARCH_LIST_ITEMS = 500

  # Raise an error if a list search param has too many items.
  #
  # @rbs name: String | Symbol -- The name of the param, for the error message.
  # @rbs items: Array[untyped] -- The items in the list.
  # @rbs return: Array[untyped] -- The items.
  # @raise [SearchError] If there are more than MAX_SEARCH_LIST_ITEMS items.
  def limit_search_list!(name, items)
    raise SearchError, "#{name} can't have more than #{MAX_SEARCH_LIST_ITEMS} items" if items.size > MAX_SEARCH_LIST_ITEMS
    items
  end

  def negate_relation
    relation = unscoped
    relation = relation.from(all.from_clause.value) if all.from_clause.value.present?
    relation = relation.joins(all.joins_values) if all.joins_values.present?
    relation.where(all.where_clause.invert.ast)
  end

  # Combine two relations like `ActiveRecord::Relation#and`, but allow structurally incompatible relations.
  def and_relation(relation)
    q = all
    raise "incompatible FROM clauses: #{q.to_sql}; #{relation.to_sql}" if !q.from_clause.empty? && q.from_clause != relation.from_clause
    raise "incompatible GROUP BY clauses: #{q.to_sql}; #{relation.to_sql}" if !q.group_values.empty? && q.group_values != relation.group_values

    q = q.select(q.select_values + relation.select_values) if !relation.select_values.empty?
    q = q.from(relation.from_clause.value) if !relation.from_clause.empty?
    q = q.joins(relation.joins_values + q.joins_values) if relation.joins_values.present?
    q = q.left_outer_joins(relation.left_outer_joins_values + q.left_outer_joins_values) if relation.left_outer_joins_values.present?
    q = q.where(relation.where_clause.ast) if relation.where_clause.present?
    q = q.group(relation.group_values) if relation.group_values.present?
    q = q.order(relation.order_values) if relation.order_values.present? && !relation.reordering_value
    q = q.reorder(relation.order_values) if relation.order_values.present? && relation.reordering_value
    q
  end

  # Search a table column by an Arel operator.
  #
  # @see https://github.com/rails/rails/blob/master/activerecord/lib/arel/predications.rb
  #
  # @example SELECT * FROM posts WHERE id <= 42
  #   Post.where_operator(:id, :lteq, 42)
  #
  # @rbs field: Symbol | String | Arel::Nodes::Node -- the name of a table column, an
  #   Arel node, or an `Arel.sql` fragment (see #arel_node)
  # @rbs operator: Symbol -- the name of an Arel::Predications method (:eq,
  #   :gt, :lt, :between, :in, :matches (LIKE), etc).
  # @rbs return: ActiveRecord::Relation
  def where_operator(field, operator, *args, **options)
    args = clamp_to_column_range(args, field)
    arel = arel_node(field).send(operator, *args, **options)
    where(arel)
  end

  def where_not_operator(field, operator, *args, **options)
    arel = arel_node(field).send(operator, *args, **options)
    where.not(arel)
  end

  def where_array_operator(attr, operator, values)
    where_operator(attr, operator, sql_array_for(attr, values))
  end

  def where_not_array_operator(attr, operator, values)
    where_not_operator(attr, operator, sql_array_for(attr, values))
  end

  def where_like(attr, value)
    value = value.escape_wildcards if value.exclude?("*")
    where_operator(attr, :matches, sql_value(value.to_escaped_for_sql_like), nil, true)
  end

  def where_not_like(attr, value)
    value = value.escape_wildcards if value.exclude?("*")
    where_operator(attr, :does_not_match, sql_value(value.to_escaped_for_sql_like), nil, true)
  end

  def where_ilike(attr, value)
    value = value.escape_wildcards if value.exclude?("*")
    where_operator(attr, :matches, sql_value(value.to_escaped_for_sql_like), nil, false)
  end

  def where_not_ilike(attr, value)
    value = value.escape_wildcards if value.exclude?("*")
    where_operator(attr, :does_not_match, sql_value(value.to_escaped_for_sql_like), nil, false)
  end

  def where_iequals(attr, value)
    value = value.escape_wildcards
    where_operator(attr, :matches, sql_value(value.to_escaped_for_sql_like), nil, false)
  end

  # https://www.postgresql.org/docs/current/static/functions-matching.html#FUNCTIONS-POSIX-REGEXP
  # "(?e)" means force use of ERE syntax; see sections 9.7.3.1 and 9.7.3.4.
  def where_regex(attr, value, flags: "e")
    where_operator(attr, :matches_regexp, sql_value("(?#{flags})" + value))
  end

  def where_not_regex(attr, value, flags: "e")
    where_operator(attr, :does_not_match_regexp, sql_value("(?#{flags})" + value))
  end

  def where_inet_matches(attr, value)
    if value.match?(/[, ]/)
      ips = limit_search_list!(attr, value.split(/[, ]+/)).map { |ip| Danbooru::IpAddress.parse(ip).to_s }
      return none if ips.any?(&:blank?)
      where("#{qualified_column_for(attr)} <<= ANY(ARRAY[?]::inet[])", ips)
    else
      ip = Danbooru::IpAddress.parse(value)
      return none if ip.nil?
      where("#{qualified_column_for(attr)} <<= ?", ip.to_s)
    end
  end

  # The && operator
  def where_array_includes_any(attr, values)
    where_array_operator(attr, :overlaps, values)
  end

  # The @> operator
  def where_array_includes_all(attr, values)
    where_array_operator(attr, :contains, values)
  end

  def where_array_includes_none(attr, values)
    where_not_array_operator(attr, :overlaps, values)
  end

  def where_array_includes_any_lower(attr, values)
    where_array_includes_any(Arel.sql("lower(#{qualified_column_for(attr)}::text)::text[]"), values.map { it.to_s.downcase })
  end

  def where_array_includes_all_lower(attr, values)
    where_array_includes_all(Arel.sql("lower(#{qualified_column_for(attr)}::text)::text[]"), values.map { it.to_s.downcase })
  end

  # `~<<` is a custom Postgres operator. It's the `~` regex operator with reversed arguments.
  def where_any_in_array_matches_regex(attr, regex, flags: "e")
    where("? ~<< ANY(#{qualified_column_for(attr)}::text[])", "(?#{flags})#{regex}")
  end

  # Perform a Postgres full-text search on an array of strings. Assumes the query is already escaped.
  # The column should have a `array_to_tsvector(column) using gin` index for best performance.
  #
  # @see https://www.postgresql.org/docs/current/datatype-textsearch.html#DATATYPE-TSQUERY
  def where_array_to_tsvector_matches(attr, query)
    where("array_to_tsvector(#{qualified_column_for(attr)}) @@ ?::tsquery", query)
  end

  def where_any_in_array_starts_with(attr, value)
    where_array_to_tsvector_matches(attr, value.to_escaped_for_tsquery + ":*")
  end

  def where_all_in_array_like(attr, patterns)
    where_array_to_tsvector_matches(attr, escape_patterns_for_tsquery(patterns).join(" & "))
  end

  def where_any_in_array_like(attr, patterns)
    where_array_to_tsvector_matches(attr, escape_patterns_for_tsquery(patterns).join(" | "))
  end

  # Match if the array contains any of these values, ignoring case.
  #
  # This builds a tsquery like `'foo' | 'bar'` and matches it against `array_to_tsvector(lower(attr))`, because that
  # can use a GIN index on `array_to_tsvector(lower(attr))`. A simpler `lower(attr) && ARRAY[...]` can't use an index
  # and scans the whole table. Each value is quoted by `to_escaped_for_tsquery`, so tsquery operators inside values
  # are matched literally.
  #
  # @rbs values: String | Array[String]
  def where_any_in_array_iequals(attr, values)
    # Empty strings are invalid inside a tsquery like `'a' | ''`.
    values = Array.wrap(values).compact_blank
    return none if values.empty?

    query = values.map { it.downcase.to_escaped_for_tsquery }.join(" | ")
    where_array_to_tsvector_matches(Arel.sql("lower(#{qualified_column_for(attr)})"), query)
  end

  def where_text_includes_lower(attr, values)
    where("lower(#{qualified_column_for(attr)}) IN (?)", values.map { it.to_s.downcase })
  end

  def where_array_count(attr, value)
    qualified_column = Arel.sql("cardinality(#{qualified_column_for(attr)})")
    where_numeric_matches(qualified_column, value)
  end

  # where_union_all(A, B, C) is like `WHERE A OR B OR C`, except it may be faster if the conditions are disjoint.
  # where_union_all(A, B) does `SELECT * FROM table WHERE id IN (SELECT id FROM table WHERE A UNION ALL SELECT id FROM table WHERE B)`
  def where_union_all(*, **)
    where_union(*, **, union_type: Arel::Nodes::UnionAll)
  end

  # where_union removes duplicate rows, where_union_all does not.
  def where_union(*relations, primary_key: :id, foreign_key: :id, union_type: Arel::Nodes::Union)
    arels = relations.map { |relation| relation.select(foreign_key).arel }
    union = arels.reduce do |left, right|
      union_type.new(left, right)
    end

    where(arel_table[primary_key].in(union))
  end

  #: (String attr, Hash[untyped, untyped] hash) -> untyped
  def where_json_contains(attr, hash)
    # Parse numbers, to match numeric JSON values when given strings from a URL. "0210" isn't valid JSON, so it stays a string.
    hash = hash.transform_values do |value|
      number = value.to_s.parse_json
      if number.is_a?(Numeric)
        number
      else
        value
      end
    end

    where("#{qualified_column_for(attr)} @> :hash", hash: hash.to_json)
  end

  #: (String attr, String key) -> untyped
  def where_json_has_key(attr, key)
    where("#{qualified_column_for(attr)} ? :key", key: key)
  end

  # https://www.postgresql.org/docs/current/textsearch-controls.html#TEXTSEARCH-PARSING-DOCUMENTS
  # https://www.postgresql.org/docs/current/textsearch-controls.html#TEXTSEARCH-PARSING-QUERIES
  def where_tsvector_matches(columns, query)
    # Queries containing only stopwords (e.g. "don't" or "a") turn into an empty query that matches nothing, so do a
    # substring search instead.
    if FullTextSearch.stopwords_only?(query)
      return Array.wrap(columns).map { |column| where_ilike(column, "*#{query.to_s.escape_wildcards}*") }.reduce(:or)
    end

    Array.wrap(columns).map do |column|
      where("(#{to_tsvector("english", arel_table[column]).to_sql}) @@ websearch_to_tsquery('pg_catalog.english', :query)", query: query)
    end.reduce(:or)
  end

  # value: "5", ">5", "<5", ">=5", "<=5", "5..10", "5,6,7"
  def where_numeric_matches(attribute, value, type = :integer)
    attribute_matches(value, attribute, type)
  end

  def where_boolean_matches(attribute, value)
    value = value.to_s

    if value.truthy?
      where(attribute => true)
    elsif value.falsy?
      where(attribute => false)
    else
      raise SearchError, "#{attribute} must be true or false"
    end
  end

  def where_text_matches(columns, query)
    columns = Array.wrap(columns)

    if query.nil?
      all
    elsif query.include?("*")
      columns.map do |column|
        where_ilike(column, query)
      end.reduce(:or)
    else
      where_tsvector_matches(columns, query)
    end
  end

  # @rbs exact: bool -- If true, only allow exact matches, not ranges. Used for hashes, so they can't be guessed one
  #   character at a time with range searches.
  # @raise [SearchError] If the value can't be parsed, like `abc` for an integer.
  def attribute_matches(value, field, type = :integer, exact: false)
    operator, arg = ValueParser.parse(value, type)
    return none if exact && !(operator in :eq | :in)

    if operator == :union
      # operator = :union, arg = [[:eq, 5], [:gt, 7], [:lt, 3]]
      relation = arg.map do |sub_operator, sub_value|
        where_operator(field, sub_operator, sub_value)
      end.reduce(:or)
    else
      relation = where_operator(field, operator, arg)
    end

    # XXX Add `IS NOT NULL` on nullable columns, so that negating the search also returns rows where the column is NULL.
    if (operator in :eq | :not_eq) && !arg.nil? && has_attribute?(field) && column_for_attribute(field).null
      relation = relation.where.not(field => nil)
    end

    relation
  rescue ValueParser::ParseError => e
    raise SearchError, e.message
  end

  # Clamp numbers, times, and durations to the range the database supports, so that values that are too large don't raise an error.
  # E.g. `id:99999999999999999999` becomes `id:2147483647` for integer columns.
  def clamp_to_column_range(arg, field)
    case arg
    when Range
      Range.new(clamp_to_column_range(arg.begin, field), clamp_to_column_range(arg.end, field), arg.exclude_end?)
    when Array
      arg.map { |value| clamp_to_column_range(value, field) }
    when ActiveSupport::Duration
      # The most that fits in a Postgres interval given in hours or seconds. Some old bans last over 100,000 years.
      [arg, 106_751_991.days].min
    when Time
      # Postgres supports 4713 BC to 294276 AD. The limits are a year inside that range, to leave room for time zones.
      arg.clamp(Time.zone.local(-4711), Time.zone.local(294_275))
    when Numeric
      # `field` may be a column name (`:id`) or an Arel attribute from another table (`MediaAsset.arel_table[:image_width]`).
      if field.is_a?(Arel::Attributes::Attribute)
        column = connection.schema_cache.columns_hash(field.relation.name)[field.name.to_s]
      else
        column = columns_hash[field.to_s]
      end

      # Computed values like `SUM(score) AS score` have no column, so clamp them to 64 bits.
      return arg unless column.nil? || column.type == :integer

      max = (2**((8 * (column&.limit || 8)) - 1)) - 1
      arg.clamp(-max - 1, max)
    else
      arg
    end
  end

  # Search the attributes listed in the policy's `searchable_attributes`.
  #
  # @see ApplicationPolicy#searchable_attributes
  def search_attributes(params, current_user:)
    SearchContext.new(all, params, current_user).search_attributes(policy(current_user).search_modes)
  end

  # Parse search params that aren't handled by `search_attributes`, like `search[min_level]=20`.
  #
  # @rbs params: Hash[untyped, untyped] -- The search params.
  # @rbs **types: Symbol | Array[Symbol] -- The type of each param: `:string`, `:integer`, `:boolean`, or a list like
  #   `[:integer]`, which can be an array (`search[category][]=1`) or a space-separated string (`search[category]=1 4`).
  # @rbs return: Hash[Symbol, untyped] -- The parsed value of each param, or nil if the param is missing or blank.
  #   Integers are clamped to the 64-bit range, so that numbers that are too large match nothing instead of raising a
  #   database error.
  # @raise [SearchError] If a param doesn't have the right type, like `search[min_level][]=20` or `search[min_level]=abc`.
  def parse_search_params!(params, **types)
    parse = lambda do |value, type|
      case [type, value]
      in [:string, String | Integer] then value.to_s
      in [:integer, Integer] then value.clamp(-(2**63), (2**63) - 1)
      in [:integer, String] then Integer(value, 10, exception: false)&.clamp(-(2**63), (2**63) - 1)
      in [:boolean, true | false] then value
      in [:boolean, String | Integer] if value.to_s.truthy? then true
      in [:boolean, String | Integer] if value.to_s.falsy? then false
      else nil
      end
    end

    types.to_h do |name, type|
      value = params[name]
      next [name, nil] if value.blank? && value != false

      if type.is_a?(Array)
        items = limit_search_list!(name, value.is_a?(String) ? value.split : Array.wrap(value))
        parsed = items.map { |item| parse[item, type.first] }
        raise SearchError, "#{name} must be a list of #{type.first}s" if parsed.any?(nil)
      else
        parsed = parse[value, type]
        raise SearchError, "#{name} must be #{{ integer: "an integer", string: "a string", boolean: "true or false" }.fetch(type)}" if parsed.nil?
      end

      [name, parsed]
    end
  end

  # Order according to the list of IDs in the given string.
  #
  # Post.order_custom("1,2,3") => [post #1, post #2, post #3]
  def order_custom(string)
    return none if string.blank?

    operator, ids = ValueParser.parse(string, :integer)
    return none unless operator in :in | :eq

    ids = Array.wrap(ids)
    in_order_of(:id, ids)
  rescue ValueParser::ParseError => e
    raise SearchError, e.message
  end

  def apply_default_order(params)
    if params[:order] == "custom"
      order_custom(params[:id])
    else
      default_order
    end
  end

  def default_order
    order(id: :desc)
  end

  private

  # A SearchContext contains private helper methods for `search_attributes`.
  class SearchContext
    attr_reader :relation, :params, :current_user

    #: (ActiveRecord::Relation relation, untyped params, User current_user) -> void
    def initialize(relation, params, current_user)
      @relation = relation
      @params = params.try(:with_indifferent_access) || params.try(:to_unsafe_h)
      @current_user = current_user
    end

    # @rbs search_modes: Hash[Symbol, Symbol] -- The attributes to search and their search modes (see
    #   ApplicationPolicy#search_modes).
    def search_attributes(search_modes)
      raise ArgumentError, "max parameter depth of 10 exceeded" if parameter_depth(params) > 10
      validate_array_sizes!(params)

      search_modes.reduce(relation) do |relation, (attribute, mode)|
        search_context(relation).search_attribute(attribute, mode)
      end
    end

    def search_attribute(name, mode = :all)
      if mode == :exact && relation.has_attribute?(name)
        search_exact_attribute(name)
      elsif mode == :exact
        raise ArgumentError, "#{name} is not an attribute, so it can't be searched by exact match"
      elsif mode != :all
        raise ArgumentError, "#{name} has an invalid search mode: #{mode}"
      elsif relation.has_attribute?(name)
        search_basic_attribute(name)
      elsif relation.reflections.key?(name.to_s)
        search_association_attribute(name)
      else
        raise ArgumentError, "#{name} is not an attribute or association"
      end
    end

    def search_basic_attribute(name)
      column = relation.column_for_attribute(name)

      if column.try(:array?)
        type = :array
        subtype = column.type
      elsif relation.defined_enums.key?(name.to_s) && column.type != :string
        type = :enum
      else
        type = column.type
      end

      validate_value_types!(name, type)

      case type
      when :string # :string is for columns of type `character varying` in the database
        search_string_attribute(name)
      when :text   # :text is for columns of type `text` in the database
        search_text_attribute(name)
      when :uuid
        search_uuid_attribute(name)
      when :boolean
        search_boolean_attribute(name)
      when :integer, :float, :datetime, :interval
        search_numeric_attribute(name, type: type)
      when :inet
        search_inet_attribute(name)
      when :enum
        search_enum_attribute(name)
      when :jsonb
        search_jsonb_attribute(name)
      when :array
        search_array_attribute(name, subtype)
      else
        raise NotImplementedError, "unhandled attribute type: #{name} (#{type})"
      end
    end

    # Only allow exact matches, so the attribute can't be discovered one character at a time with wildcard or range searches.
    def search_exact_attribute(attr)
      %w[_not _present _gt _gteq _lt _lteq _like _ilike _not_like _not_ilike _regex _not_regex _lower_array _lower_comma _lower_space _matches].each do |operator|
        raise SearchError, "#{attr} only allows exact matches (#{attr}#{operator} isn't allowed)" unless params[:"#{attr}#{operator}"].nil?
      end

      %W[#{attr} #{attr}_eq #{attr}_not_eq #{attr}_comma #{attr}_space].each do |key|
        raise SearchError, "#{key} must be a string" unless params[key].nil? || (params[key] in String | Integer)
      end
      raise SearchError, "#{attr}_array must be a list of strings" unless Array.wrap(params[:"#{attr}_array"]).all? { it in String | Integer }

      # Reject values the attribute can't hold, like "abc" for an integer or an invalid email address. They're cast to
      # nil, so they would search for NULL instead of matching nothing.
      type = relation.type_for_attribute(attr)
      {
        attr => [params[attr]],
        "#{attr}_eq" => [params[:"#{attr}_eq"]],
        "#{attr}_not_eq" => [params[:"#{attr}_not_eq"]],
        "#{attr}_array" => Array.wrap(params[:"#{attr}_array"]),
        "#{attr}_comma" => params[:"#{attr}_comma"].to_s.split(","),
        "#{attr}_space" => params[:"#{attr}_space"].to_s.split,
      }.each do |key, values|
        raise SearchError, "#{key} has an invalid value" if values.compact_blank.any? { |value| type.serialize(type.cast(value.to_s)).nil? }
      end

      relation = self.relation
      relation = visible(relation, attr).where(attr => params[attr].to_s) if params[attr].present?
      relation = visible(relation, attr).where(attr => params[:"#{attr}_eq"].to_s) if params[:"#{attr}_eq"].present?
      relation = visible(relation, attr).where.not(attr => params[:"#{attr}_not_eq"].to_s) if params[:"#{attr}_not_eq"].present?
      relation = visible(relation, attr).where(attr => Array.wrap(params[:"#{attr}_array"]).map(&:to_s)) if params[:"#{attr}_array"].present?
      relation = visible(relation, attr).where(attr => list_param(:"#{attr}_comma", params[:"#{attr}_comma"].to_s.split(","))) if params[:"#{attr}_comma"].present?
      relation = visible(relation, attr).where(attr => list_param(:"#{attr}_space", params[:"#{attr}_space"].to_s.split)) if params[:"#{attr}_space"].present?
      relation
    end

    # Raise an error for search params with the wrong type, like `search[name][x]=1` or `search[name_like][]=a`. Most
    # operators take a single value, and some take either a single value or a list of values.
    def validate_value_types!(name, type)
      numeric_operators = ["", "_not", "_present", "_eq", "_not_eq", "_gt", "_gteq", "_lt", "_lteq"]
      singular_name = name.to_s.singularize

      case type
      when :string, :text
        list_keys = ["", "_eq", "_not_eq", "_array", "_lower_array"].map { "#{name}#{it}" }
        single_keys = %w[_present _like _ilike _not_like _not_ilike _regex _not_regex _comma _space _lower_comma _lower_space].map { "#{name}#{it}" }
        single_keys << "#{name}_matches" if type == :text
      when :uuid
        list_keys = ["", "_eq", "_not_eq"].map { "#{name}#{it}" }
      when :boolean, :inet
        single_keys = [name.to_s]
      when :integer, :float, :datetime, :interval
        single_keys = numeric_operators.map { "#{name}#{it}" }
      when :enum
        single_keys = [name.to_s, "#{name}_not", *numeric_operators.map { "#{name}_id#{it}" }]
      when :jsonb
        raise SearchError, "#{name} has an invalid value" if params[name].present? && !params[name].is_a?(Hash)
        single_keys = ["#{name}_has_key", "has_#{name}"]
      when :array
        list_keys = %w[_include_any_array _include_all_array _include_any_lower_array _include_all_lower_array].map { "#{name}#{it}" }
        single_keys = [*%w[_include_any _include_all _include_any_lower _include_all_lower].map { "#{name}#{it}" }, "any_#{singular_name}_matches_regex", "#{singular_name}_count"]
      end

      # JSON request bodies can contain numbers and booleans, which are converted to strings where needed. Booleans are
      # only allowed for true/false params, so `search[id_eq]=true` isn't cast to `id = 1`.
      boolean_keys = ["#{name}_present", "has_#{name}"]
      boolean_keys << name.to_s if type == :boolean
      boolean_keys << "#{name}_id_present" if type == :enum
      single_value = ->(value, key = nil) { (value in String | Integer | Float) || (key.in?(boolean_keys) && (value in true | false)) }

      Array(single_keys).each do |key|
        raise SearchError, "#{key} must be a string or integer" unless params[key].nil? || single_value.call(params[key], key)
      end

      Array(list_keys).each do |key|
        value = params[key]
        next if value.nil? || single_value.call(value) || (value.is_a?(Array) && value.all?(&single_value))
        raise SearchError, "#{key} must be a string or integer, or a list of them"
      end
    end

    def search_numeric_attribute(attr, key: attr, type: :integer)
      relation = self.relation

      if params[key].present?
        relation = visible(relation, attr).where_numeric_matches(attr, params[key], type)
      end

      if params[:"#{key}_not"].present?
        # WHERE NOT (score = 1) OR score IS NULL. Not `id NOT IN (...)`, which doesn't work for composite primary keys.
        matches = relation.unscoped.where_numeric_matches(attr, params[:"#{key}_not"], type)
        relation = visible(relation, attr).where(matches.where_clause.ast.not.or(relation.arel_table[attr].eq(nil)))
      end

      present = boolean_param(:"#{key}_present")

      if present == true
        relation = visible(relation, attr).where.not(attr => nil)
      end

      if present == false
        relation = visible(relation, attr).where(attr => nil)
      end

      if params[:"#{key}_eq"].present?
        relation = visible(relation, attr).where_operator(attr, *comparison(:"#{key}_eq", :eq, type))
      end

      if params[:"#{key}_not_eq"].present?
        relation = visible(relation, attr).where_operator(attr, *comparison(:"#{key}_not_eq", :not_eq, type))
      end

      if params[:"#{key}_gt"].present?
        relation = visible(relation, attr).where_operator(attr, *comparison(:"#{key}_gt", :gt, type))
      end

      if params[:"#{key}_gteq"].present?
        relation = visible(relation, attr).where_operator(attr, *comparison(:"#{key}_gteq", :gteq, type))
      end

      if params[:"#{key}_lt"].present?
        relation = visible(relation, attr).where_operator(attr, *comparison(:"#{key}_lt", :lt, type))
      end

      if params[:"#{key}_lteq"].present?
        relation = visible(relation, attr).where_operator(attr, *comparison(:"#{key}_lteq", :lteq, type))
      end

      relation
    end

    # Parse a param like `search[id_gt]=1234` into the operator and value for `where_operator`. Don't use the raw param,
    # because Rails silently casts invalid values, like `foo` to `0`.
    #
    # @rbs key: Symbol -- The name of the param, like `:created_at_gt`
    # @rbs operator: Symbol -- The comparison (:eq, :not_eq, :gt, :gteq, :lt, or :lteq)
    # @rbs type: Symbol -- The type of the attribute (:integer, :float, :datetime, or :interval)
    # @rbs return: [Symbol, untyped] -- The operator name and the value
    # @raise [SearchError] If the value can't be parsed, like `abc` for an integer.
    def comparison(key, operator, type)
      ValueParser.parse_comparison(operator, params[key], type)
    rescue ValueParser::ParseError
      expected = { interval: "a duration, like 1d or 2 weeks", integer: "an integer", float: "a number", datetime: "a date, like 2021-11-05" }
      raise SearchError, "#{key} must be #{expected.fetch(type)}"
    end

    def search_string_attribute(attr)
      relation = self.relation

      if params[attr].present?
        relation = visible(relation, attr).where(attr => params[attr])
      end

      present = boolean_param(:"#{attr}_present")

      if present == true
        relation = visible(relation, attr).where.not(attr => "")
      end

      if present == false
        relation = visible(relation, attr).where(attr => "")
      end

      if params[:"#{attr}_eq"].present?
        relation = visible(relation, attr).where(attr => params[:"#{attr}_eq"])
      end

      if params[:"#{attr}_not_eq"].present?
        relation = visible(relation, attr).where.not(attr => params[:"#{attr}_not_eq"])
      end

      if params[:"#{attr}_like"].present?
        relation = visible(relation, attr).where_like(attr, params[:"#{attr}_like"].to_s)
      end

      if params[:"#{attr}_ilike"].present?
        relation = visible(relation, attr).where_ilike(attr, params[:"#{attr}_ilike"].to_s)
      end

      if params[:"#{attr}_not_like"].present?
        relation = visible(relation, attr).where_not_like(attr, params[:"#{attr}_not_like"].to_s)
      end

      if params[:"#{attr}_not_ilike"].present?
        relation = visible(relation, attr).where_not_ilike(attr, params[:"#{attr}_not_ilike"].to_s)
      end

      if params[:"#{attr}_regex"].present?
        relation = visible(relation, attr).where_regex(attr, params[:"#{attr}_regex"].to_s)
      end

      if params[:"#{attr}_not_regex"].present?
        relation = visible(relation, attr).where_not_regex(attr, params[:"#{attr}_not_regex"].to_s)
      end

      if params[:"#{attr}_array"].present?
        relation = visible(relation, attr).where(attr => params[:"#{attr}_array"])
      end

      if params[:"#{attr}_comma"].present?
        relation = visible(relation, attr).where(attr => list_param(:"#{attr}_comma", params[:"#{attr}_comma"].to_s.split(",")))
      end

      if params[:"#{attr}_space"].present?
        relation = visible(relation, attr).where(attr => list_param(:"#{attr}_space", params[:"#{attr}_space"].to_s.split))
      end

      if params[:"#{attr}_lower_array"].present?
        relation = visible(relation, attr).where_text_includes_lower(attr, Array.wrap(params[:"#{attr}_lower_array"]))
      end

      if params[:"#{attr}_lower_comma"].present?
        relation = visible(relation, attr).where_text_includes_lower(attr, list_param(:"#{attr}_lower_comma", params[:"#{attr}_lower_comma"].to_s.split(",")))
      end

      if params[:"#{attr}_lower_space"].present?
        relation = visible(relation, attr).where_text_includes_lower(attr, list_param(:"#{attr}_lower_space", params[:"#{attr}_lower_space"].to_s.split))
      end

      relation
    end

    def search_text_attribute(attr)
      relation = search_string_attribute(attr)

      if params[:"#{attr}_matches"].present?
        relation = visible(relation, attr).where_text_matches(attr, params[:"#{attr}_matches"].to_s)
      end

      relation
    end

    def search_uuid_attribute(attr)
      relation = self.relation

      if params[attr].present?
        relation = visible(relation, attr).where(attr => params[attr])
      end

      if params[:"#{attr}_eq"].present?
        relation = visible(relation, attr).where(attr => params[:"#{attr}_eq"])
      end

      if params[:"#{attr}_not_eq"].present?
        relation = visible(relation, attr).where.not(attr => params[:"#{attr}_not_eq"])
      end

      relation
    end

    def search_boolean_attribute(attr)
      relation = self.relation

      if params[attr].present? || params[attr] == false
        relation = visible(relation, attr).where_boolean_matches(attr, params[attr])
      end

      relation
    end

    def search_inet_attribute(attr)
      relation = self.relation

      if params[attr].present?
        relation = visible(relation, attr).where_inet_matches(attr, params[attr].to_s)
      end

      relation
    end

    def search_jsonb_attribute(name)
      relation = self.relation

      if params[name].present?
        relation = visible(relation, name).where_json_contains(name, params[name])
      end

      if params["#{name}_has_key"]
        relation = visible(relation, name).where_json_has_key(name, params["#{name}_has_key"].to_s)
      end

      has_value = boolean_param(:"has_#{name}")

      if has_value == true
        relation = visible(relation, name).where.not(name => "{}")
      elsif has_value == false
        relation = visible(relation, name).where(name => "{}")
      end

      relation
    end

    def search_enum_attribute(name)
      relation = self.relation

      # Split on commas, then on spaces unless the value is an enum name with spaces (e.g. "Bugs & Features"). Drop
      # unknown names, because Rails would turn them into `IS NULL`.
      enum_names = relation.defined_enums[name.to_s].keys.index_by(&:downcase)
      parse_values = lambda do |key|
        values = params[key].to_s.split(",").map(&:strip).flat_map { |v| enum_names.key?(v.downcase) ? [v] : v.split }
        list_param(key, values).filter_map { |v| enum_names.fetch(v.downcase) { v if v.match?(/\A[0-9]+\z/) } }
      end

      if params[name].present?
        relation = visible(relation, name).where(name => parse_values.call(name))
      end

      if params[:"#{name}_not"].present?
        relation = visible(relation, name).where.not(name => parse_values.call(:"#{name}_not"))
      end

      relation = search_context(relation).search_numeric_attribute(name, key: :"#{name}_id")

      relation
    end

    def search_array_attribute(name, type)
      relation = self.relation
      singular_name = name.to_s.singularize

      if params[:"#{name}_include_any"].present?
        relation = visible(relation, name).where_array_includes_any(name, array_items(name, :"#{name}_include_any", type))
      end

      if params[:"#{name}_include_all"].present?
        relation = visible(relation, name).where_array_includes_all(name, array_items(name, :"#{name}_include_all", type))
      end

      if params[:"#{name}_include_any_array"].present?
        relation = visible(relation, name).where_array_includes_any(name, array_items(name, :"#{name}_include_any_array", type))
      end

      if params[:"#{name}_include_all_array"].present?
        relation = visible(relation, name).where_array_includes_all(name, array_items(name, :"#{name}_include_all_array", type))
      end

      if params[:"#{name}_include_any_lower"].present?
        relation = visible(relation, name).where_array_includes_any_lower(name, list_param(:"#{name}_include_any_lower", params[:"#{name}_include_any_lower"].to_s.scan(/[^[:space:]]+/)))
      end

      if params[:"#{name}_include_all_lower"].present?
        relation = visible(relation, name).where_array_includes_all_lower(name, list_param(:"#{name}_include_all_lower", params[:"#{name}_include_all_lower"].to_s.scan(/[^[:space:]]+/)))
      end

      if params[:"#{name}_include_any_lower_array"].present?
        relation = visible(relation, name).where_array_includes_any_lower(name, Array.wrap(params[:"#{name}_include_any_lower_array"]))
      end

      if params[:"#{name}_include_all_lower_array"].present?
        relation = visible(relation, name).where_array_includes_all_lower(name, Array.wrap(params[:"#{name}_include_all_lower_array"]))
      end

      if params[:"any_#{singular_name}_matches_regex"].present?
        relation = visible(relation, name).where_any_in_array_matches_regex(name, params[:"any_#{singular_name}_matches_regex"].to_s)
      end

      if params[:"#{singular_name}_count"].present?
        relation = visible(relation, name).where_array_count(name, params[:"#{singular_name}_count"])
      end

      relation
    end

    # Parse the items of an array search, like `search[post_ids_include_any]=1 2` (a space-separated list) or
    # `search[post_ids_include_any_array][]=1` (an array). Integer lists may also be comma-separated, like
    # `search[post_ids_include_any]=1,2`. The items are converted to the column's type, because Postgres can't
    # compare arrays of different types.
    def array_items(name, key, type)
      item = (type == :integer) ? /[^[:space:],]+/ : /[^[:space:]]+/
      items = key.end_with?("_array") ? Array.wrap(params[key]) : list_param(key, params[key].to_s.scan(item))
      return items.map(&:to_s) unless type == :integer

      raise SearchError, "#{key} must be a list of integers" if items.empty?

      items = items.map { Integer(it.to_s, 10, exception: false) || raise(SearchError, "#{key} must be a list of integers") }
      relation.clamp_to_column_range(items, name)
    end

    def search_association_attribute(attr)
      association = relation.reflect_on_association(attr)
      relation = self.relation
      raise SearchError, "#{attr} has an invalid value" if params[attr].present? && !parameter_hash?(params[attr])

      if association.polymorphic?
        return search_polymorphic_attribute(attr)
      end

      if association.belongs_to?
        relation = search_attribute(association.foreign_key)
      end

      model = association.klass
      if model == User && params["#{attr}_name"].present?
        name = relation.parse_search_params!(params, "#{attr}_name": :string).values.sole
        # Load the user first, because a subquery can keep Postgres from using an index to sort the results.
        relation = where_association(visible(relation, attr), association, [User.visible(current_user).find_by_name(name)].compact)
      end

      if model == Post && params["#{attr}_tags_match"].present?
        posts = Post.user_tag_match(params["#{attr}_tags_match"], current_user).reorder(nil)

        if association.through_reflection? && !association.through_reflection.through_reflection?
          relation = visible(relation, attr).includes(association.through_reflection.name).where(association.through_reflection.name => { attr => posts })
        else
          relation = where_association(visible(relation, attr), association, posts)
        end
      end

      has_value = boolean_param(:"has_#{attr}")

      if !has_value.nil?
        relation = search_context(relation).search_has_include(attr, has_value, model)
      end

      if parameter_hash?(params[attr])
        subquery = model.visible(current_user).search(params[attr], current_user).reorder(nil)
        relation = where_association(visible(relation, attr), association, subquery)
      end

      relation
    end

    # Find records whose association contains a record in the subquery.
    def where_association(relation, association, subquery)
      association, subquery = resolve_through_association(association, subquery)
      relation.where(association.name => subquery)
    end

    # Turn a search on a `through` association into a search on the direct association it starts from. Handles ones that
    # go through another `through` association, like Upload -> upload_media_assets -> media_assets -> posts.
    #
    # @rbs subquery: ActiveRecord::Relation | Array[ApplicationRecord] -- The records to find in the association.
    # @rbs return: [ActiveRecord::Reflection, ActiveRecord::Relation | Array[ApplicationRecord]] -- The direct
    #   association, and the records to find in it.
    def resolve_through_association(association, subquery)
      return [association, subquery] unless association.through_reflection?

      through_association = association.through_reflection
      through_subquery = through_association.klass.visible(current_user).where(association.source_reflection.name => subquery)
      resolve_through_association(through_association, through_subquery)
    end

    def search_polymorphic_attribute(attr)
      model_keys = ((relation.model_types || []) & params.keys)
      # The user can only logically specify one model at a time, so more than that should return no results
      return relation.none if model_keys.length > 1

      relation = self.relation
      model_key = model_keys[0]
      raise SearchError, "#{model_key} has an invalid value" if model_key && params[model_key].present? && !parameter_hash?(params[model_key])

      if model_keys.length == 1 && parameter_hash?(params[model_key])
        # Returning none here for the same reason specified above
        return relation.none if params["#{attr}_type"].present? && params["#{attr}_type"] != model_key
        model = Kernel.const_get(model_key)
        relation = visible(relation, attr).where(attr => model.visible(current_user).search(params[model_key], current_user))
      end

      relation = search_context(relation).search_attribute("#{attr}_id")
      relation = search_context(relation).search_attribute("#{attr}_type")

      relation
    end

    def boolean_param(name)
      relation.parse_search_params!(params, name => :boolean)[name]
    end

    def search_has_include(name, exists, model)
      if relation.column_names.include?("#{name}_id")
        return exists ? visible(relation, name).where.not("#{name}_id" => nil) : visible(relation, name).where("#{name}_id" => nil)
      end

      association, records = resolve_through_association(relation.reflect_on_association(name), model.visible(current_user).model_restriction)
      records = records.where(association.type => relation.polymorphic_name) if association.type # for `has_many as: :model` associations

      model_exists = records.where(records.arel_table[association.join_primary_key].eq(relation.arel_table[association.join_foreign_key])).arel.exists
      if exists
        visible(relation, name).attribute_restriction(name).where(model_exists)
      else
        visible(relation, name).attribute_restriction(name).where.not(model_exists)
      end
    end

    # Restrict the results that are visible to the user based on what they're searching for.
    def visible(relation, attr)
      relation.policy(current_user).visible_for_search(relation, attr.to_sym)
    end

    # Raise an error for array params with too many items, like `search[name][]=a&search[name][]=b&...`.
    def validate_array_sizes!(params)
      params.each do |key, value|
        if value.is_a?(Array)
          list_param(key, value.flatten)
        elsif parameter_hash?(value)
          validate_array_sizes!(value)
        end
      end
    end

    def list_param(name, items)
      relation.limit_search_list!(name, items)
    end

    def parameter_depth(params)
      return 0 if params.values.empty?
      1 + params.values.map { |v| parameter_hash?(v) ? parameter_depth(v) : 1 }.max
    end

    def parameter_hash?(params)
      params.present? && params.respond_to?(:each_value)
    end

    def search_context(relation)
      SearchContext.new(relation, params, current_user)
    end
  end

  # @rbs attr: Symbol | String | Arel::Attributes::Attribute | Arel::Nodes::SqlLiteral -- The name of a column, an Arel
  #   attribute like `Tag.arel_table[:words]`, or an `Arel.sql` fragment.
  # @rbs return: String -- The column name qualified with the table name, like `"posts"."id"`, or the SQL fragment as
  #   is.
  # @raise [ArgumentError] If `attr` is a string that isn't the name of a column.
  def qualified_column_for(attr)
    case attr
    when Arel::Nodes::SqlLiteral
      attr
    when Arel::Attributes::Attribute
      "#{connection.quote_table_name(attr.relation.table_alias || attr.relation.name)}.#{connection.quote_column_name(attr.name)}"
    else
      raise ArgumentError, "#{attr.inspect} is not a column of #{table_name}; use Arel.sql for raw SQL" unless has_attribute?(attr)

      "#{quoted_table_name}.#{connection.quote_column_name(column_for_attribute(attr).name)}"
    end
  end

  # @rbs patterns: Array[String] -- An array of wildcard patterns to escape for a tsquery search.
  def escape_patterns_for_tsquery(patterns)
    patterns.map do |pattern|
      if pattern.ends_with?("*")
        pattern.delete_suffix("*").to_escaped_for_tsquery + ":*"
      else
        pattern.to_escaped_for_tsquery
      end
    end
  end

  # Convert a column name to an Arel node.
  #
  # @rbs field: Symbol | String | Arel::Nodes::Node | Arel::Attributes::Attribute | Arel::Nodes::SqlLiteral -- The name
  #   of a column, an Arel node, or an `Arel.sql` fragment.
  # @rbs return: Arel::Expressions -- The Arel node.
  # @raise [ArgumentError] If `field` is a string that isn't the name of a column.
  def arel_node(field)
    if Arel.arel_node?(field)
      field
    elsif has_attribute?(field)
      arel_table[field]
    else
      raise ArgumentError, "#{field.inspect} is not a column of #{table_name}; use Arel.sql for raw SQL"
    end
  end

  def sql_value(value)
    case value
    in _ if Arel.arel_node?(value)
      value
    in Symbol
      arel_table[value]
    in Array
      sql_array(value)
    else
      Arel::Nodes.build_quoted(value)
    end
  end

  # Convert a Ruby array to an SQL array. An empty array becomes '{}', an untyped literal that takes the type of the
  # other side, because `ARRAY[]` needs an explicit type and `ARRAY[NULL]` is a text[].
  #
  # @example Post.sql_array([1, 2]).to_s == "ARRAY[1,2]"
  # @example Post.sql_array([]).to_s == "'{}'"
  #: (Array[untyped] array) -> Arel::Nodes::SqlLiteral
  def sql_array(array)
    return Arel.sql("'{}'") if array.empty?

    Arel.sql(ActiveRecord::Base.sanitize_sql(["ARRAY[?]", array]))
  end

  # Like `sql_array`, but typed to match `attr`, because `ARRAY['x']` is a text[], which Postgres can't compare to a
  # varchar[] column. Cast the array instead of the column so that indexes on the column can be used.
  #: (untyped attr, Array[untyped] array) -> Arel::Nodes::SqlLiteral
  def sql_array_for(attr, array)
    if has_attribute?(attr) && column_for_attribute(attr).sql_type == "character varying"
      Arel.sql("#{sql_array(array)}::character varying[]")
    else
      sql_array(array)
    end
  end

  # @example Tag.sql_function(:sum, Tag.arel_table[:post_count]).to_sql == "SUM(tags.post_count)"
  def sql_function(name, *args)
    Arel::Nodes::NamedFunction.new(name.to_s, args.map { |arg| sql_value(arg) })
  end

  # @example Note.to_tsvector("pg_catalog.english", :body).to_sql == "to_tsvector('pg_catalog.english', notes.body)"
  # https://www.postgresql.org/docs/current/textsearch-controls.html#TEXTSEARCH-PARSING-DOCUMENTS
  def to_tsvector(config, column)
    sql_function(:to_tsvector, config, column)
  end
end
