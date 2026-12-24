# frozen_string_literal: true

# Parse a simple inequality expression into an operator and value. Used for parsing
# metatag values (e.g. `score:>5`) and URL params (e.g. /comments?search[score]=>5).
#
# @example
#
#   RangeParser.parse("5")      => [:eq, 5]
#   RangeParser.parse(">5")     => [:gt, 5]
#   RangeParser.parse(">=5")    => [:gteq, 5]
#   RangeParser.parse("<5")     => [:lt, 5]
#   RangeParser.parse("<=5")    => [:lteq, 5]
#   RangeParser.parse("5..")    => [:gteq, 5]
#   RangeParser.parse("..5")    => [:lteq, 5]
#   RangeParser.parse("5..10")  => [:between, (5..10)]
#   RangeParser.parse("5...10") => [:between, (5...10)]
#   RangeParser.parse("5,6,7")  => [:in, [5, 6, 7]]
#   RangeParser.parse("5,7..9") => [:union, [[:eq, 5], [:between, (7..9)]]]
#   RangeParser.parse("any")    => [:not_eq, nil]
#   RangeParser.parse("none")   => [:eq, nil]
#
#   # Dates without a time include the whole day.
#   RangeParser.parse("2026-11-01..2026-11-21", :date)       => [:between, (2026-11-01 00:00...2026-11-22 00:00)]
#   RangeParser.parse("<=2026-11-21", :date)                 => [:lt, 2026-11-22 00:00]
#   RangeParser.parse("2026-11-01..2026-11-21T12:00", :date) => [:between, (2026-11-01 00:00..2026-11-21 12:00)]
#
class RangeParser
  class ParseError < StandardError; end

  # The maximum number of items in a list (e.g. `1,2,3` or `>5,<3`).
  MAX_ITEMS = 1_000

  attr_reader :string, :type, :max_items

  def self.parse(...)
    new(...).parse
  end

  # @rbs string: String -- The expression to parse
  # @rbs type: Symbol -- The type of the expression (:enum, :integer, :float, :md5, :date, :datetime, :age, :interval,
  #   :ratio, or :filesize)
  # @rbs max_items: Integer -- The maximum number of items in a list
  def initialize(string, type = :integer, max_items: MAX_ITEMS)
    @string = string.to_s.normalize_whitespace.strip
    @type = type
    @max_items = max_items
    @string = @string.gsub(/(\d{4}-\d{1,2}-\d{1,2}) +(?=\d{1,2}:\d)/, '\1T') if type.in?([:date, :datetime]) # "2026-11-01 15:00" => "2026-11-01T15:00", so it isn't parsed as a list
  end

  # Parse a string expression into an operator and value.
  # @rbs return: [Symbol, untyped] -- The operator name and the value
  def parse
    # The /m flag makes `.` match newlines, so text after a newline is parsed as part of the value instead of being ignored.
    range = case string
    in _ if type == :enum
      [:in, items.map { |x| parse_value(x) }]
    in /[, ]/ if string.match?(/<|>|\.\./) || (type.in?([:date, :datetime, :age]) && items.present?) # >A,<B,C..D, or a list of dates or ages
      [:union, items.map { |x| RangeParser.parse(x, type) }]
    in /[, ]/ # A,B,C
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

  def items
    items = string.split(/[, ]+/, max_items + 2).map(&:strip).compact_blank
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

    when :integer
      raise ParseError, "'#{string}' is not a valid integer" unless string.match?(/\A[+-]?\d+\z/)
      string.to_i

    when :float
      # "5", "-5.5", "5.", ".5", "1e3"
      raise ParseError, "'#{string}' is not a valid number" unless string.match?(/\A[+-]?(?:\d+(?:\.\d*)?|\.\d+)(?:[eE][+-]?\d+)?\z/)
      string.to_f

    when :duration # accepts durations (1m30s) or timecodes (1:30)
      DurationParser.parse(string).to_f

    when :md5
      raise ParseError, "'#{string}' is not a valid MD5" unless string.match?(/\A[0-9a-fA-F]{32}\z/)
      string.downcase

    when :date, :datetime
      # Plain numbers are ambiguous: `3600` could be an age in seconds, and `211105` would be a date in the year 21.
      if type == :datetime && string.match?(/\A[+-]?\d+\.?\d*\z/)
        raise ParseError, "'#{string}' is not a valid date. Use a date like 2021-11-05"
      end

      date = Time.zone.parse(string)
      raise ParseError, "'#{string}' is not a valid date" if date.nil?
      clamp_time(date)

    when :age
      clamp_time(DurationParser.parse_duration(string).ago)

    when :interval
      DurationParser.parse_duration(string)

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

  # Clamp a time to the years Postgres supports (4713 BC to 294276 AD), so that dates that are too far away don't raise an
  # error. The limits are a year inside that range, to leave room for time zones and for ranges that end the next day.
  #
  #: (ActiveSupport::TimeWithZone time) -> ActiveSupport::TimeWithZone
  def clamp_time(time)
    time.clamp(Time.zone.local(-4711), Time.zone.local(294_275))
  end
end
