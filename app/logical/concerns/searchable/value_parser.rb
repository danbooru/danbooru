# frozen_string_literal: true

# Parse a search value, like a number, date, list, or range, into an operator and value. Used for parsing
# metatag values (e.g. `score:>5`) and URL params (e.g. /comments?search[score]=>5).
#
# @example
#
#   ValueParser.parse("5")      => [:eq, 5]
#   ValueParser.parse(">5")     => [:gt, 5]
#   ValueParser.parse(">=5")    => [:gteq, 5]
#   ValueParser.parse("<5")     => [:lt, 5]
#   ValueParser.parse("<=5")    => [:lteq, 5]
#   ValueParser.parse("5..")    => [:gteq, 5]
#   ValueParser.parse("..5")    => [:lteq, 5]
#   ValueParser.parse("5..10")  => [:between, (5..10)]
#   ValueParser.parse("5...10") => [:between, (5...10)]
#   ValueParser.parse("5,6,7")  => [:in, [5, 6, 7]]
#   ValueParser.parse("5,7..9") => [:union, [[:eq, 5], [:between, (7..9)]]]
#   ValueParser.parse("any")    => [:not_eq, nil]
#   ValueParser.parse("none")   => [:eq, nil]
#
#   # Dates without a time include the whole day.
#   ValueParser.parse("2026-11-01..2026-11-21", :date)       => [:between, (2026-11-01 00:00...2026-11-22 00:00)]
#   ValueParser.parse("<=2026-11-21", :date)                 => [:lt, 2026-11-22 00:00]
#   ValueParser.parse("2026-11-01..2026-11-21T12:00", :date) => [:between, (2026-11-01 00:00..2026-11-21 12:00)]
#
class Searchable::ValueParser
  class ParseError < StandardError; end
  class ListTooLongError < ParseError; end

  # The maximum number of items in a list (e.g. `1,2,3` or `>5,<3`).
  MAX_ITEMS = 1_000

  # Checked before parsing dates, because Time.zone.parse guesses a date from almost any text, like "foo-monday", and
  # ignores the parts it doesn't understand, like the time zone in "20211105T1500+09:00".
  DATE_FORMAT = %r{
    \A(?:
      (?:
        \d{4,6}(?<y>[-/.])\d{1,2}\k<y>\d{1,2} |             # 2021-11-05, 2021/11/5, 2021.11.05
        \d{1,2}(?<d>[-/.])\d{1,2}\k<d>\d{4}                 # 05-11-2021, 5/11/2021, 5.11.2021 (the day comes first)
      )
      (?:
        (?:T|[ ]+)\d{1,2}:\d{2}(?::\d{2}(?:\.\d{1,9})?)?    # T15:00, T15:00:30, T15:00:30.123
        (?:[ ]*(?:Z|UTC|[+-](?:[01]\d|2[0-3])(?::?[0-5]\d)?))?  # Z, UTC, -05:00, -0500, -05
      )? |
      \d{8}(?:T\d{4}(?:\d{2})?(?:Z|[+-](?:[01]\d|2[0-3])[0-5]\d)?)? # 20211105, 20211105T1500, 20211105T150030Z
    )\z
  }x

  # 1w, 1.5d, .5d, 1d12h, 1m30 (the last unit defaults to seconds)
  AGE_FORMAT = /\A(?:(?:\d*\.)?\d+[a-zA-Z]+)+(?:(?:\d*\.)?\d+)?\z/

  attr_reader :string, :type, :max_items

  def self.parse(...)
    new(...).parse
  end

  # Parse the value of a comparison param, like `search[created_at_gt]=1w`, without allowing lists, ranges, or `any` and
  # `none`. Greater ages are older, so `created_at_gt=1w` means the same as `created_at=>1w`.
  #
  # @rbs operator: Symbol -- The comparison (:eq, :not_eq, :gt, :gteq, :lt, or :lteq)
  # @rbs string: String -- The value to parse
  # @rbs type: Symbol -- The type of the value
  # @rbs return: [Symbol, untyped] -- The operator name and the value
  def self.parse_comparison(operator, string, type)
    parser = new(string, type)
    value = parser.parse_value(parser.string)
    raise ParseError, "'#{parser.string}' is not a single age" if parser.type == :age && parser.items.many?

    case [parser.type, operator]
    in :age, :eq
      [:between, value.all_day]
    in :age, :not_eq
      [:not_between, value.all_day]
    in :age, _
      parser.reverse_range([operator, value])
    else
      [operator, value]
    end
  end

  # Parse a param that takes a plain value or a list of values, without allowing operators, ranges, or `any` and `none`.
  #
  # @example
  #   ValueParser.parse_param("20", :integer)           => 20
  #   ValueParser.parse_param("1,2 3", [:integer])      => [1, 2, 3]
  #   ValueParser.parse_param(["a b", "c"], [:string])  => ["a b", "c"]
  #   ValueParser.parse_param("a b", [:string])         => ["a", "b"]
  #   ValueParser.parse_param("a b,c", [:string, { split: "," }])    => ["a b", "c"]
  #   ValueParser.parse_param("a b,c", [:string, { split: false }])  => ["a b,c"]
  #   ValueParser.parse_param("5", { gt: :integer })    => [:gt, 5]
  #
  # @rbs value: untyped -- The param, which can be any type of JSON value
  # @rbs type: untyped -- One of:
  #   * :string, :integer, :boolean, :enum, :ip, or :hash.
  #   * :expression, a string like `>5` or `1,2,3` to be parsed later with `parse`.
  #   * A list like `[:integer]`, which can be an array or a string. Strings are split on spaces, and also on commas
  #     unless it's a list of strings. Use `split:` to split on another separator or with a proc, or `split: false` to
  #     treat a string as a single item. Blank names are ignored in arrays of enums, like `["", "active"]` from a
  #     multi-select.
  #   * A comparison like `{ gt: :integer }` (see `parse_comparison`).
  # @rbs max_items: Integer -- The maximum number of items in a list
  # @rbs return: untyped -- The parsed value, or an array of them for a list
  # @raise [ListTooLongError] If a list has too many items
  # @raise [ParseError] If the value doesn't have the right type, or is an empty list
  def self.parse_param(value, type, max_items: MAX_ITEMS)
    case [type, value]
    in [[item_type, *], Array]
      value = value.reject { it.is_a?(String) && it.blank? } if item_type == :enum
      raise ParseError, "List can't be empty" if value.empty?
      raise ListTooLongError, "can't have more than #{max_items} items" if value.size > max_items
      value.map { |item| parse_param(item, item_type) }
    in [[item_type, { split: Proc => split }], String]
      parse_param(split.call(value), [item_type], max_items: max_items)
    in [[item_type, { split: String => separator }], String]
      parse_param(value.split(separator), [item_type], max_items: max_items)
    in [[:string], String]
      parse_param(value.scan(/[^[:space:]]+/), type, max_items: max_items)
    in [[:integer | :enum | :ip], String]
      parse_param(value.scan(/[^[:space:],]+/), type, max_items: max_items)
    in [[item_type, *], _]
      [parse_param(value, item_type)]
    in [Hash, String | Integer | Float]
      operator, value_type = type.first
      parse_comparison(operator, value, value_type)
    in [:hash, _] if value.respond_to?(:each_value) # a Hash or ActionController::Parameters
      value
    in [:string | :expression, String | Integer | Float]
      value.to_s
    in [:boolean, true | false]
      value
    in [:integer | :boolean | :enum | :ip, String | Integer]
      parser = new(value, type)
      parser.parse_value(parser.string)
    else
      raise ParseError, "'#{value}' is not a valid #{type}"
    end
  end

  # Describe what `parse_param` accepts, for error messages like "min_level must be an integer".
  #
  # @rbs type: untyped -- The type given to `parse_param`
  # @rbs return: String
  def self.describe_type(type)
    case type
    in [item_type, *]
      { string: "a list of strings", integer: "a list of integers", enum: "a list of names", ip: "a list of IP addresses" }.fetch(item_type)
    in Hash
      describe_type(type.values.sole)
    else
      {
        string: "a string", integer: "an integer", float: "a number", boolean: "true or false", enum: "a name",
        ip: "an IP address", hash: "a hash", expression: "a single value, a comma-separated list, or a range",
        datetime: "a date, like 2021-11-05", interval: "a duration, like 1d or 2 weeks",
      }.fetch(type)
    end
  end

  # @rbs string: String -- The expression to parse
  # @rbs type: Symbol -- The type of the expression (:enum, :boolean, :ip, :integer, :float, :md5, :date, :datetime, :age,
  #   :interval, :ratio, or :filesize)
  #   A :datetime can also be an age, like `<1w`.
  # @rbs max_items: Integer -- The maximum number of items in a list
  def initialize(string, type = :integer, max_items: MAX_ITEMS)
    # Don't use `normalize_whitespace`, because it removes zero-width spaces, so `1\u200B2` would be read as `12`.
    # Squeeze spaces because `separator` is quadratic on long runs of them.
    @string = string.to_s.normalize_spaces.normalize_eol.squeeze(" ").strip
    @type = type
    @type = :age if type == :datetime && age?
    @max_items = max_items
  end

  # Parse a string expression into an operator and value.
  # @rbs return: [Symbol, untyped] -- The operator name and the value
  def parse
    # The /m flag makes `.` match newlines, so text after a newline is parsed as part of the value instead of being ignored.
    range = case string
    in _ if type == :enum
      [:in, items.map { |x| parse_value(x) }]
    in ^(separator) if string.match?(/<|>|\.\./) || (type.in?([:date, :datetime, :age]) && items.present?) # >A,<B,C..D, or a list of dates or ages
      [:union, items.map { |x| self.class.parse(x, type) }]
    in ^(separator) # A,B,C
      [:in, items.map { |x| parse_value(x) }]
    in /\A(.+?)\.\.\.(.+)/m # A...B
      lo, hi = [parse_value($1), parse_value($2)].sort
      [:between, (lo...hi)]
    in /\A(.+?)\.\.(.+)/m # A..B
      lo, hi = $1, $2
      lo, hi = hi, lo if parse_value(lo) >= end_value(hi)
      whole_day?(hi) ? [:between, (parse_value(lo)...end_value(hi))] : [:between, (parse_value(lo)..end_value(hi))]
    in /\A<=(.+)/m | /\A\.\.(.+)/m # <=A, ..A
      value = end_value($1)
      whole_day?($1) ? [:lt, value] : [:lteq, value]
    in /\A<(.+)/m # <A
      [:lt, parse_value($1)]
    in /\A>=(.+)/m | /\A(.+)\.\.\z/m # >=A, A..
      [:gteq, parse_value($1)]
    in /\A>(.+)/m # >A
      value = end_value($1)
      whole_day?($1) ? [:gteq, value] : [:gt, value]
    in "any"
      [:not_eq, nil]
    in "none"
      [:eq, nil]
    in _ if type in :float | :duration
      value = parse_value(string)
      [:between, ((value * 0.95)..(value * 1.05))] # add a 5% tolerance for float/duration values
    in /[km]b?\z/i if type == :filesize
      value = parse_value(string)
      [:between, ((value * 0.95)..(value * 1.05))] # add a 5% tolerance for filesize values
    in _ if type in :date | :age
      value = parse_value(string)
      [:between, value.all_day]
    in _ if type == :datetime
      value = parse_value(string)
      whole_day?(string) ? [:between, value.all_day] : [:eq, value]
    else
      [:eq, parse_value(string)]
    end

    range = reverse_range(range) if type == :age
    range
  end

  # Whether every part of the string is an age, like `<1w` or `1d..2d`. Compact timestamps like `20260201T012344Z` also
  # match the age format, so they have to be excluded.
  def age? #: bool
    # "<1w" => ["1w"], "1d..2d" => ["1d", "2d"], ">=1.5d, none" => ["1.5d"]
    parts = string.split(/[, <>=]+|\.{2,}/).compact_blank - ["any", "none"]
    parts.present? && parts.all? { |part| part.match?(AGE_FORMAT) && !part.match?(DATE_FORMAT) }
  end

  # The separator between items in a list. The spaces in a date like "2026-11-01 15:00 -0500" don't separate items.
  #
  #: () -> Regexp
  def separator
    type.in?([:date, :datetime]) ? /(?:,| ++(?!\d{1,2}:\d|(?:Z|UTC|[+-]\d{2}(?::?\d{2})?)(?:[, .]|\z)))[, ]*/ : /[, ]+/
  end

  def items
    items = string.split(separator, max_items + 2).map(&:strip).compact_blank
    raise ParseError, "Can't search for more than #{max_items} items in a list" if items.size > max_items
    items
  end

  def reverse_range(range)
    case range
    in [:lteq, value]
      [:gteq, value]
    in [:lt, value]
      [:gt, value]
    in [:gteq, value]
      [:lteq, value]
    in [:gt, value]
      [:lt, value]
    else
      range
    end
  end

  # Whether the value is a date without a time, which means the whole day in ranges. `..2026-11-21` ends at the end of
  # Nov 21, while `..2026-11-21T12:00` ends at noon.
  #
  # @rbs string: String -- A value that has already been parsed successfully with `parse_value`.
  # @rbs return: bool
  def whole_day?(string)
    type.in?([:date, :datetime]) && !Date._parse(string).key?(:hour)
  end

  # The end of a value: the next midnight for a date without a time, or the value itself otherwise.
  #
  #: (String string) -> untyped
  def end_value(string)
    value = parse_value(string)
    whole_day?(string) ? value.tomorrow.beginning_of_day : value
  end

  # Parse a simple string value into a Ruby type.
  #
  #: (String string) -> untyped
  def parse_value(string)
    raise ParseError, "Search value can't be blank" if string.blank?

    case type
    when :enum
      string.downcase

    when :boolean
      raise ParseError, "'#{string}' is not true or false" unless string.truthy? || string.falsy?
      string.truthy?

    when :ip
      Danbooru::IpAddress.parse(string) || raise(ParseError, "'#{string}' is not a valid IP address")

    when :integer
      raise ParseError, "'#{string}' is not a valid integer" unless string.match?(/\A[+-]?\d+\z/)
      string.to_i

    when :float
      # "5", "-5.5", "5.", ".5", "1e3"
      raise ParseError, "'#{string}' is not a valid number" unless string.match?(/\A[+-]?(?:\d+(?:\.\d*)?|\.\d+)(?:[eE][+-]?\d+)?\z/)
      string.to_f

    when :duration # accepts durations (1m30s) or timecodes (1:30)
      Searchable::DurationParser.parse(string).to_f

    when :md5
      raise ParseError, "'#{string}' is not a valid MD5" unless string.match?(/\A[0-9a-fA-F]{32}\z/)
      string.downcase

    when :date, :datetime
      # Plain numbers are ambiguous for datetimes: `20211105` could also be an age in seconds.
      if !string.match?(DATE_FORMAT) || (type == :datetime && string.match?(/\A\d+\z/))
        raise ParseError, "'#{string}' is not a valid date. Use the format YYYY-MM-DD"
      end

      Time.zone.parse(string)

    when :age
      Searchable::DurationParser.parse_duration(string).ago

    when :interval
      Searchable::DurationParser.parse_duration(string)

    when :ratio
      # "16:9", "16/9", "1.78", ".5", "178e-2"
      number = /(?:\d{1,20}(?:\.\d{0,50})?|\.\d{1,50})(?:[eE][+-]?\d{1,2})?/
      raise ParseError, "'#{string}' is not a valid ratio" unless string.match?(%r{\A[+-]?#{number}(?:[:/]#{number})?\z}o)

      Rational(string.tr(":", "/")).to_f.round(2) # raises ZeroDivisionError if the denominator is zero

    when :filesize
      raise ParseError, "'#{string}' is not a valid file size" unless string =~ /\A(\d+(?:\.\d*)?|\d*\.\d+)([kKmM]?)[bB]?\z/

      size = Float($1)
      unit = $2

      case unit
      when /m/i
        conversion_factor = 1024 * 1024
      when /k/i
        conversion_factor = 1024
      else
        conversion_factor = 1
      end

      (size * conversion_factor).to_i

    else
      raise NotImplementedError, "unrecognized type #{type} for #{string}"
    end
  rescue ArgumentError, ZeroDivisionError, FloatDomainError
    name = { float: "number", age: "duration", interval: "duration", datetime: "date", filesize: "file size" }.fetch(type, type)
    raise ParseError, "'#{string}' is not a valid #{name}"
  end
end
