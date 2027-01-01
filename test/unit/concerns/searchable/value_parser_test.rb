# frozen_string_literal: true

require "test_helper"

class ValueParserTest < ActiveSupport::TestCase
  context "Searchable::ValueParser.parse with a list of items" do
    should "allow up to MAX_ITEMS items" do
      ids = (1..Searchable::ValueParser::MAX_ITEMS).to_a

      assert_equal([:in, ids], Searchable::ValueParser.parse(ids.join(",")))
      assert_equal([:in, ids], Searchable::ValueParser.parse(ids.join(" ")))
      assert_equal([:union, ids.map { [:gt, it] }], Searchable::ValueParser.parse(ids.map { ">#{it}" }.join(",")))
      assert_equal([:in, ids.map(&:to_s)], Searchable::ValueParser.parse(ids.join(","), :enum))
      assert_equal([:in, ids], Searchable::ValueParser.parse(",#{ids.join(",")},"))
    end

    should "ignore empty items" do
      assert_equal([:in, [1, 2]], Searchable::ValueParser.parse("1,2,"))
      assert_equal([:in, [1, 2]], Searchable::ValueParser.parse(",1,,2"))
      assert_equal([:in, [1, 2]], Searchable::ValueParser.parse("1, 2"))
    end

    should "raise ParseError when there are more than `max_items` items" do
      assert_equal([:in, [1, 2]], Searchable::ValueParser.parse("1,2", max_items: 2))
      assert_equal([:union, [[:gt, 1], [:lt, 2]]], Searchable::ValueParser.parse(">1,<2", max_items: 2))
      assert_raises(Searchable::ValueParser::ParseError) { Searchable::ValueParser.parse("1,2,3", max_items: 2) }
      assert_raises(Searchable::ValueParser::ParseError) { Searchable::ValueParser.parse(">1,<2,3", max_items: 2) }
      assert_raises(Searchable::ValueParser::ParseError) { Searchable::ValueParser.parse("a,b,c", :enum, max_items: 2) }
    end
  end

  context "Searchable::ValueParser.parse with type :ratio" do
    should "parse numbers and ratios" do
      assert_equal([:eq, 1.78], Searchable::ValueParser.parse("16:9", :ratio))
      assert_equal([:eq, 1.78], Searchable::ValueParser.parse("16/9", :ratio))
      assert_equal([:eq, 1.78], Searchable::ValueParser.parse("1.78", :ratio))
      assert_equal([:eq, 1.78], Searchable::ValueParser.parse("1.7777777777777777777777777777778", :ratio))
      assert_equal([:eq, 1.83], Searchable::ValueParser.parse("16.5:9", :ratio))
      assert_equal([:eq, 0.5], Searchable::ValueParser.parse(".5", :ratio))
      assert_equal([:eq, 1.78], Searchable::ValueParser.parse("178e-2", :ratio))
      assert_equal([:eq, -1.0], Searchable::ValueParser.parse("-1", :ratio))
      assert_equal([:gt, 1.33], Searchable::ValueParser.parse(">4:3", :ratio))
      assert_equal([:between, (1.0..2.0)], Searchable::ValueParser.parse("1:1..2:1", :ratio))
    end

    should "not allow invalid ratios" do
      assert_raises(Searchable::ValueParser::ParseError) { Searchable::ValueParser.parse("1e100", :ratio) }
      assert_raises(Searchable::ValueParser::ParseError) { Searchable::ValueParser.parse("1:1e100", :ratio) }
      assert_raises(Searchable::ValueParser::ParseError) { Searchable::ValueParser.parse("1e1_0_0", :ratio) }
      assert_raises(Searchable::ValueParser::ParseError) { Searchable::ValueParser.parse("1" * 100, :ratio) }
      assert_raises(Searchable::ValueParser::ParseError) { Searchable::ValueParser.parse("1e-100", :ratio) }
      assert_raises(Searchable::ValueParser::ParseError) { Searchable::ValueParser.parse("1:#{"1" * 21}", :ratio) }
      assert_raises(Searchable::ValueParser::ParseError) { Searchable::ValueParser.parse("1.#{"1" * 51}", :ratio) }
      assert_raises(Searchable::ValueParser::ParseError) { Searchable::ValueParser.parse(".#{"1" * 51}", :ratio) }
      assert_raises(Searchable::ValueParser::ParseError) { Searchable::ValueParser.parse("1:0", :ratio) }
      assert_raises(Searchable::ValueParser::ParseError) { Searchable::ValueParser.parse("1:2:3", :ratio) }
      assert_raises(Searchable::ValueParser::ParseError) { Searchable::ValueParser.parse("foo", :ratio) }
    end
  end

  context "Searchable::ValueParser.parse with an invalid value" do
    should "raise ParseError with a message saying what's wrong" do
      assert_equal("'foo' is not a valid integer", assert_raises(Searchable::ValueParser::ParseError) { Searchable::ValueParser.parse("foo") }.message)
      assert_equal("Search value can't be blank", assert_raises(Searchable::ValueParser::ParseError) { Searchable::ValueParser.parse("") }.message)
      assert_equal("Search value can't be blank", assert_raises(Searchable::ValueParser::ParseError) { Searchable::ValueParser.parse("", :md5) }.message)
      assert_equal("'42.0' is not a valid integer", assert_raises(Searchable::ValueParser::ParseError) { Searchable::ValueParser.parse(">42.0") }.message)
      assert_equal("'foo' is not a valid number", assert_raises(Searchable::ValueParser::ParseError) { Searchable::ValueParser.parse("foo", :float) }.message)
      assert_equal("'1:0' is not a valid ratio", assert_raises(Searchable::ValueParser::ParseError) { Searchable::ValueParser.parse("1:0", :ratio) }.message)
      assert_equal("'foo' is not a valid ratio", assert_raises(Searchable::ValueParser::ParseError) { Searchable::ValueParser.parse("foo", :ratio) }.message)
      assert_equal("'2021-13-01' is not a valid date", assert_raises(Searchable::ValueParser::ParseError) { Searchable::ValueParser.parse("2021-13-01", :date) }.message)
      assert_equal("'foo' is not a valid date. Use the format YYYY-MM-DD", assert_raises(Searchable::ValueParser::ParseError) { Searchable::ValueParser.parse("foo", :date) }.message)
      assert_equal("'foo' is not a valid duration", assert_raises(Searchable::ValueParser::ParseError) { Searchable::ValueParser.parse("foo", :age) }.message)
      assert_equal("'foo' is not a valid duration", assert_raises(Searchable::ValueParser::ParseError) { Searchable::ValueParser.parse("foo", :duration) }.message)
      assert_equal("'foo' is not a valid MD5", assert_raises(Searchable::ValueParser::ParseError) { Searchable::ValueParser.parse("foo", :md5) }.message)
      assert_equal("'foo' is not a valid file size", assert_raises(Searchable::ValueParser::ParseError) { Searchable::ValueParser.parse("foo", :filesize) }.message)
    end

    should "ignore whitespace around the value" do
      assert_equal(Searchable::ValueParser.parse("5k", :filesize), Searchable::ValueParser.parse("5k\n", :filesize))
      assert_equal(Searchable::ValueParser.parse(">5k", :filesize), Searchable::ValueParser.parse(">5k\n", :filesize))
      assert_equal(Searchable::ValueParser.parse("1k..5k", :filesize), Searchable::ValueParser.parse("1k..5k\r\n", :filesize))
      assert_equal([:eq, 5], Searchable::ValueParser.parse("\t5\u00A0", :integer))
      assert_equal([:in, [1, 2]], Searchable::ValueParser.parse("1\u30002\n", :integer))
      assert_equal([:in, [1, 2, 3]], Searchable::ValueParser.parse("1,\n2,\r\n3", :integer))
      assert_equal([:not_eq, nil], Searchable::ValueParser.parse("any\n", :integer))
      assert_equal(Searchable::ValueParser.parse("2021-01-01", :date), Searchable::ValueParser.parse("2021-01-01\n", :date))
    end

    should "raise ParseError for zero-width spaces" do
      assert_raises(Searchable::ValueParser::ParseError) { Searchable::ValueParser.parse("1234\u200B5678", :integer) }
      assert_raises(Searchable::ValueParser::ParseError) { Searchable::ValueParser.parse("5\u200B", :integer) }
      assert_raises(Searchable::ValueParser::ParseError) { Searchable::ValueParser.parse_comparison(:eq, "1\u200B2", :integer) }
    end

    should "raise ParseError for a newline inside the value" do
      assert_raises(Searchable::ValueParser::ParseError) { Searchable::ValueParser.parse("5k\n..", :filesize) }
      assert_raises(Searchable::ValueParser::ParseError) { Searchable::ValueParser.parse("5k\nfoo", :filesize) }
      assert_raises(Searchable::ValueParser::ParseError) { Searchable::ValueParser.parse("5\n6", :integer) }
    end

    should "raise ParseError for numbers with underscores or a hex prefix" do
      assert_raises(Searchable::ValueParser::ParseError) { Searchable::ValueParser.parse("1_000", :integer) }
      assert_raises(Searchable::ValueParser::ParseError) { Searchable::ValueParser.parse("1_0.5", :float) }
      assert_equal("'0x1A' is not a valid number", assert_raises(Searchable::ValueParser::ParseError) { Searchable::ValueParser.parse("0x1A", :float) }.message)
      assert_raises(Searchable::ValueParser::ParseError) { Searchable::ValueParser.parse(".", :float) }
    end

    should "allow signs, decimal points, and exponents in numbers" do
      assert_equal([:eq, 5], Searchable::ValueParser.parse("+5", :integer))
      assert_equal([:gt, -5], Searchable::ValueParser.parse(">-5", :integer))
      assert_equal([:gt, 5.0], Searchable::ValueParser.parse(">5.", :float))
      assert_equal([:gt, 0.5], Searchable::ValueParser.parse(">.5", :float))
      assert_equal([:gt, -1500.0], Searchable::ValueParser.parse(">-1.5e3", :float))
    end

    should "raise ParseError for a range with text after a newline" do
      assert_raises(Searchable::ValueParser::ParseError) { Searchable::ValueParser.parse(">5\nfoo", :integer) }
      assert_raises(Searchable::ValueParser::ParseError) { Searchable::ValueParser.parse("<=5\nfoo", :integer) }
      assert_raises(Searchable::ValueParser::ParseError) { Searchable::ValueParser.parse("1..5\nfoo", :integer) }
    end
  end

  context "Searchable::ValueParser.parse with type :duration" do
    should "parse instants with 5% tolerance" do
      assert_equal([:between, (57.0..63.0)], Searchable::ValueParser.parse("1min", :duration))
      assert_equal([:between, (85.5..94.5)], Searchable::ValueParser.parse("90", :duration))
      assert_equal([:between, (85.5..94.5)], Searchable::ValueParser.parse("1:30", :duration))
      assert_equal([:between, ((3765.0 * 0.95)..(3765.0 * 1.05))], Searchable::ValueParser.parse("01:02:45", :duration))
      assert_equal([:between, ((15.123 * 0.95)..(15.123 * 1.05))], Searchable::ValueParser.parse("0:15.123", :duration))
    end

    should "parse ranges without tolerance" do
      assert_equal([:gt, 90.0], Searchable::ValueParser.parse(">90", :duration))
      assert_equal([:gt, 90.0], Searchable::ValueParser.parse(">90s", :duration))
      assert_equal([:gt, 90.0], Searchable::ValueParser.parse(">1m30s", :duration))
      assert_equal([:gt, 90.0], Searchable::ValueParser.parse(">1:30", :duration))
      assert_equal([:gteq, 90.0], Searchable::ValueParser.parse(">=1:30", :duration))
      assert_equal([:lt, 90.0], Searchable::ValueParser.parse("<1:30", :duration))
      assert_equal([:lteq, 90.0], Searchable::ValueParser.parse("<=1:30", :duration))
      assert_equal([:between, (30.0..90.0)], Searchable::ValueParser.parse("0:30..1:30", :duration))
      assert_equal([:between, (30.0..90.0)], Searchable::ValueParser.parse("30s..1m30s", :duration))
    end

    should "raise ParseError on invalid duration" do
      assert_raises(Searchable::ValueParser::ParseError) { Searchable::ValueParser.parse("abc", :duration) }
    end
  end

  context "Searchable::ValueParser.parse_comparison" do
    should "return the operator and value" do
      assert_equal([:gt, 5], Searchable::ValueParser.parse_comparison(:gt, "5", :integer))
      assert_equal([:lteq, 1.day], Searchable::ValueParser.parse_comparison(:lteq, "1d", :interval))
      assert_equal([:gt, Time.zone.parse("2021-11-05")], Searchable::ValueParser.parse_comparison(:gt, "2021-11-05", :datetime))
      assert_equal([:lteq, Time.utc(2026, 2, 1, 1, 23, 44)], Searchable::ValueParser.parse_comparison(:lteq, "20260201T012344Z", :datetime))
    end

    should "treat greater ages as older" do
      freeze_time do
        assert_equal([:lt, 1.week.ago], Searchable::ValueParser.parse_comparison(:gt, "1w", :datetime))
        assert_equal([:lteq, 36.hours.ago], Searchable::ValueParser.parse_comparison(:gteq, "1d12h", :datetime))
        assert_equal([:gt, 12.hours.ago], Searchable::ValueParser.parse_comparison(:lt, ".5d", :datetime))
        assert_equal([:lt, 90.minutes.ago], Searchable::ValueParser.parse_comparison(:gt, "1h30m", :datetime))
        assert_equal([:lt, 90.seconds.ago], Searchable::ValueParser.parse_comparison(:gt, "1m30", :datetime))
        assert_equal([:gteq, 1.week.ago], Searchable::ValueParser.parse_comparison(:lteq, " 1w ", :datetime))
        assert_equal([:between, 1.week.ago.all_day], Searchable::ValueParser.parse_comparison(:eq, "1w", :datetime))
        assert_equal([:not_between, 1.week.ago.all_day], Searchable::ValueParser.parse_comparison(:not_eq, "1w", :datetime))
      end
    end

    should "raise ParseError for anything but a single value" do
      assert_raises(Searchable::ValueParser::ParseError) { Searchable::ValueParser.parse_comparison(:gt, "1,2", :integer) }
      assert_raises(Searchable::ValueParser::ParseError) { Searchable::ValueParser.parse_comparison(:gt, "<1w", :datetime) }
      assert_raises(Searchable::ValueParser::ParseError) { Searchable::ValueParser.parse_comparison(:gt, "1d..2d", :datetime) }
      assert_raises(Searchable::ValueParser::ParseError) { Searchable::ValueParser.parse_comparison(:eq, "1d 12h", :datetime) }
      assert_raises(Searchable::ValueParser::ParseError) { Searchable::ValueParser.parse_comparison(:eq, "any", :datetime) }
    end
  end

  context "Searchable::ValueParser.parse_param" do
    should "parse single values" do
      assert_equal(20, Searchable::ValueParser.parse_param("20", :integer))
      assert_equal(20, Searchable::ValueParser.parse_param(20, :integer))
      assert_equal("a  b", Searchable::ValueParser.parse_param("a  b", :string))
      assert_equal("5", Searchable::ValueParser.parse_param(5, :string))
      assert_equal(true, Searchable::ValueParser.parse_param("yes", :boolean))
      assert_equal(false, Searchable::ValueParser.parse_param(0, :boolean))
      assert_equal(false, Searchable::ValueParser.parse_param(false, :boolean))
    end

    should "parse lists" do
      assert_equal([1, 2, 3], Searchable::ValueParser.parse_param("1, 2\u30003", [:integer]))
      assert_equal([1, 2], Searchable::ValueParser.parse_param(["1", 2], [:integer]))
      assert_equal([1], Searchable::ValueParser.parse_param(1, [:integer]))
      assert_equal(["a,b", "c"], Searchable::ValueParser.parse_param("a,b c", [:string]))
      assert_equal(["a b"], Searchable::ValueParser.parse_param(["a b"], [:string]))
      assert_equal(["1.1.1.1", "10.0.0.0/8"], Searchable::ValueParser.parse_param("1.1.1.1, 10.0.0.1/8", [:ip]).map(&:to_s))
    end

    should "split lists on the given separator" do
      assert_equal(["a b", "c"], Searchable::ValueParser.parse_param("a b,c", [:string, { split: "," }]))
      assert_equal(["a b", "c"], Searchable::ValueParser.parse_param(["a b", "c"], [:string, { split: "," }]))
      assert_equal(["a b,c"], Searchable::ValueParser.parse_param("a b,c", [:string, { split: false }]))
      assert_equal(["a", "b"], Searchable::ValueParser.parse_param("a|B", [:enum, { split: ->(string) { string.split("|") }}]))
      assert_equal(["a", "b"], Searchable::ValueParser.parse_param(["", "a", " ", "B"], [:enum]))
      assert_raises(Searchable::ValueParser::ParseError) { Searchable::ValueParser.parse_param([""], [:enum]) }
      assert_raises(Searchable::ValueParser::ParseError) { Searchable::ValueParser.parse_param(",", [:string, { split: "," }]) }
      assert_raises(Searchable::ValueParser::ListTooLongError) { Searchable::ValueParser.parse_param("a,b,c", [:string, { split: "," }], max_items: 2) }
    end

    should "parse hashes" do
      assert_equal({ "a" => "b" }, Searchable::ValueParser.parse_param({ "a" => "b" }, :hash))
      assert_raises(Searchable::ValueParser::ParseError) { Searchable::ValueParser.parse_param("a", :hash) }
      assert_raises(Searchable::ValueParser::ParseError) { Searchable::ValueParser.parse_param(["a"], :hash) }
      assert_raises(Searchable::ValueParser::ParseError) { Searchable::ValueParser.parse_param(false, :hash) }
    end

    should "parse comparisons" do
      assert_equal([:gt, 5], Searchable::ValueParser.parse_param("5", { gt: :integer }))
      assert_equal([:lteq, 1.5], Searchable::ValueParser.parse_param(1.5, { lteq: :float }))
      assert_raises(Searchable::ValueParser::ParseError) { Searchable::ValueParser.parse_param(">5", { gt: :integer }) }
      assert_raises(Searchable::ValueParser::ParseError) { Searchable::ValueParser.parse_param(["5"], { gt: :integer }) }
      assert_raises(Searchable::ValueParser::ParseError) { Searchable::ValueParser.parse_param(true, { gt: :integer }) }
    end

    should "raise ListTooLongError for lists with more than `max_items` items" do
      assert_equal([1, 2], Searchable::ValueParser.parse_param("1,2", [:integer], max_items: 2))
      assert_raises(Searchable::ValueParser::ListTooLongError) { Searchable::ValueParser.parse_param("1,2,3", [:integer], max_items: 2) }
      assert_raises(Searchable::ValueParser::ListTooLongError) { Searchable::ValueParser.parse_param("a b c", [:string], max_items: 2) }
      assert_raises(Searchable::ValueParser::ListTooLongError) { Searchable::ValueParser.parse_param(["a", "b", "c"], [:string], max_items: 2) }
    end

    should "raise ParseError for values of the wrong type" do
      assert_raises(Searchable::ValueParser::ParseError) { Searchable::ValueParser.parse_param(">5", :integer) }
      assert_raises(Searchable::ValueParser::ParseError) { Searchable::ValueParser.parse_param("any", :integer) }
      assert_raises(Searchable::ValueParser::ParseError) { Searchable::ValueParser.parse_param(1.5, :integer) }
      assert_raises(Searchable::ValueParser::ParseError) { Searchable::ValueParser.parse_param(true, :integer) }
      assert_raises(Searchable::ValueParser::ParseError) { Searchable::ValueParser.parse_param("abc", :boolean) }
      assert_raises(Searchable::ValueParser::ParseError) { Searchable::ValueParser.parse_param(["a"], :string) }
      assert_raises(Searchable::ValueParser::ParseError) { Searchable::ValueParser.parse_param({ "a" => "b" }, :string) }
      assert_raises(Searchable::ValueParser::ParseError) { Searchable::ValueParser.parse_param([["a"]], [:string]) }
      assert_raises(Searchable::ValueParser::ParseError) { Searchable::ValueParser.parse_param({ "a" => "b" }, [:string]) }
      assert_raises(Searchable::ValueParser::ParseError) { Searchable::ValueParser.parse_param(",", [:integer]) }
    end
  end

  context "Searchable::ValueParser.parse with type :age" do
    should "not parse timecodes for :age type" do
      assert_raises(Searchable::ValueParser::ParseError) { Searchable::ValueParser.parse("1:30", :age) }
    end
  end

  context "Searchable::ValueParser.parse with type :interval" do
    should "not parse timecodes for :interval type" do
      assert_raises(Searchable::ValueParser::ParseError) { Searchable::ValueParser.parse("1:30", :interval) }
    end
  end

  context "Searchable::ValueParser.parse with type :date" do
    should "treat dates without a time as whole days" do
      assert_equal([:between, (Time.zone.parse("2026-11-01")...Time.zone.parse("2026-11-22"))], Searchable::ValueParser.parse("2026-11-01..2026-11-21", :date))
      assert_equal([:between, (Time.zone.parse("2026-11-01")...Time.zone.parse("2026-11-22"))], Searchable::ValueParser.parse("2026-11-21..2026-11-01", :date))
      assert_equal([:between, (Time.zone.parse("2026-11-21")...Time.zone.parse("2026-11-22"))], Searchable::ValueParser.parse("2026-11-21..2026-11-21", :date))
      assert_equal([:between, (Time.zone.parse("2026-11-01")...Time.zone.parse("2026-11-21"))], Searchable::ValueParser.parse("2026-11-01...2026-11-21", :date))
      assert_equal([:gteq, Time.zone.parse("2026-11-21")], Searchable::ValueParser.parse(">=2026-11-21", :date))
      assert_equal([:gteq, Time.zone.parse("2026-11-21")], Searchable::ValueParser.parse("2026-11-21..", :date))
      assert_equal([:gteq, Time.zone.parse("2026-11-22")], Searchable::ValueParser.parse(">2026-11-21", :date))
      assert_equal([:lt, Time.zone.parse("2026-11-22")], Searchable::ValueParser.parse("<=2026-11-21", :date))
      assert_equal([:lt, Time.zone.parse("2026-11-22")], Searchable::ValueParser.parse("..2026-11-21", :date))
      assert_equal([:lt, Time.zone.parse("2026-11-21")], Searchable::ValueParser.parse("<2026-11-21", :date))
      assert_equal([:between, Time.zone.parse("2026-11-21").all_day], Searchable::ValueParser.parse("2026-11-21", :date))
      assert_equal([:union, [[:lt, Time.zone.parse("2026-11-02")], [:gteq, Time.zone.parse("2026-11-22")]]], Searchable::ValueParser.parse("<=2026-11-01,>2026-11-21", :date))
    end

    should "treat dates with a time as exact times" do
      assert_equal([:between, (Time.zone.parse("2026-11-01 06:00")..Time.zone.parse("2026-11-21 15:00"))], Searchable::ValueParser.parse("2026-11-01T06:00..2026-11-21T15:00", :date))
      assert_equal([:between, (Time.zone.parse("2026-11-01 06:00")...Time.zone.parse("2026-11-22"))], Searchable::ValueParser.parse("2026-11-01T06:00..2026-11-21", :date))
      assert_equal([:between, (Time.zone.parse("2026-11-01")..Time.zone.parse("2026-11-21 15:00"))], Searchable::ValueParser.parse("2026-11-01..2026-11-21T15:00", :date))
      assert_equal([:gt, Time.zone.parse("2026-11-21 15:00")], Searchable::ValueParser.parse(">2026-11-21T15:00", :date))
      assert_equal([:lteq, Time.zone.parse("2026-11-21 15:00")], Searchable::ValueParser.parse("<=2026-11-21T15:00", :date))
      assert_equal([:lteq, Time.zone.parse("2026-11-21 00:00")], Searchable::ValueParser.parse("..2026-11-21T00:00", :date))
      assert_equal([:between, (Time.zone.parse("2026-11-21 12:00")...Time.zone.parse("2026-11-22"))], Searchable::ValueParser.parse("2026-11-21T12:00..2026-11-21", :date))
      assert_equal([:between, (Time.zone.parse("2026-11-21")..Time.zone.parse("2026-11-22 12:00"))], Searchable::ValueParser.parse("2026-11-22T12:00..2026-11-21", :date))
      assert_equal([:between, (Time.zone.parse("2026-11-20")..Time.zone.parse("2026-11-21"))], Searchable::ValueParser.parse("2026-11-21T00:00..2026-11-20", :date))
    end

    should "swap reversed date ranges" do
      assert_equal([:between, (Time.zone.parse("2026-11-01")...Time.zone.parse("2026-11-22"))], Searchable::ValueParser.parse("2026-11-21..2026-11-01", :date))
      assert_equal([:between, (Time.zone.parse("2026-11-20")...Time.zone.parse("2026-11-22"))], Searchable::ValueParser.parse("2026-11-21..2026-11-20", :date))
    end

    should "include the whole day for each date in a list" do
      days = [[:between, Time.zone.parse("2026-11-01").all_day], [:between, Time.zone.parse("2026-11-21").all_day]]

      assert_equal([:union, days], Searchable::ValueParser.parse("2026-11-01,2026-11-21", :date))
      assert_equal([:union, days], Searchable::ValueParser.parse("2026-11-01,2026-11-21", :datetime))
      assert_equal([:union, [days.first, [:eq, Time.zone.parse("2026-11-21 15:00")]]], Searchable::ValueParser.parse("2026-11-01,2026-11-21T15:00", :datetime))
    end

    should "include the whole day for each age in a list" do
      travel_to(Time.zone.parse("2026-11-21 12:00")) do
        days = [[:between, Time.zone.parse("2026-11-20").all_day], [:between, Time.zone.parse("2026-11-19").all_day]]

        assert_equal([:union, days], Searchable::ValueParser.parse("1d,2d", :age))
      end
    end

    should "parse a date and time separated by a space as one value" do
      assert_equal([:eq, Time.zone.parse("2026-11-01 15:00")], Searchable::ValueParser.parse("2026-11-01 15:00", :datetime))
      assert_equal([:gt, Time.zone.parse("2026-11-01 09:00")], Searchable::ValueParser.parse(">2026-11-01 9:00", :datetime))
      assert_equal([:eq, Time.zone.parse("2026-11-05 15:00")], Searchable::ValueParser.parse("2026/11/5 15:00", :datetime))
      assert_equal([:eq, Time.utc(2026, 11, 1, 20)], Searchable::ValueParser.parse("2026-11-01 15:00:00 -0500", :datetime))
      assert_equal([:gteq, Time.utc(2026, 11, 1, 15)], Searchable::ValueParser.parse("2026-11-01 15:00 UTC..", :datetime))
      assert_equal([:union, [[:eq, Time.utc(2026, 11, 1, 15)], [:eq, Time.utc(2026, 11, 2, 15)]]], Searchable::ValueParser.parse("2026-11-01 15:00 Z 2026-11-02 15:00 +00:00", :datetime))
      assert_equal([:union, [[:eq, Time.zone.parse("2026-11-01 15:00")], [:between, Time.zone.parse("2026-11-21").all_day]]], Searchable::ValueParser.parse("2026-11-01 15:00 2026-11-21", :datetime))
    end

    should "parse a date and time separated by many spaces" do
      assert_equal([:eq, Time.zone.parse("2026-11-01 15:00")], Searchable::ValueParser.parse("2026-11-01#{" " * 10_000}15:00", :datetime))
    end

    should "match nothing for an empty list" do
      assert_equal([:in, []], Searchable::ValueParser.parse(",", :date))
      assert_equal([:in, []], Searchable::ValueParser.parse(",", :datetime))
      assert_equal([:in, []], Searchable::ValueParser.parse(",", :age))
    end

    should "use whole days for type :datetime" do
      assert_equal([:between, (Time.zone.parse("2026-11-01")...Time.zone.parse("2026-11-22"))], Searchable::ValueParser.parse("2026-11-01..2026-11-21", :datetime))
      assert_equal([:lt, Time.zone.parse("2026-11-22")], Searchable::ValueParser.parse("<=2026-11-21", :datetime))
      assert_equal([:gt, Time.zone.parse("2026-11-21 15:00")], Searchable::ValueParser.parse(">2026-11-21T15:00", :datetime))
      assert_equal([:between, Time.zone.parse("2026-11-21").all_day], Searchable::ValueParser.parse("2026-11-21", :datetime))
      assert_equal([:eq, Time.zone.parse("2026-11-21 15:00")], Searchable::ValueParser.parse("2026-11-21T15:00", :datetime))
    end

    should "not parse plain numbers for type :datetime" do
      assert_equal("'20211105' is not a valid date. Use the format YYYY-MM-DD", assert_raises(Searchable::ValueParser::ParseError) { Searchable::ValueParser.parse("20211105", :datetime) }.message)
      assert_raises(Searchable::ValueParser::ParseError) { Searchable::ValueParser.parse("<3600", :datetime) }
      assert_raises(Searchable::ValueParser::ParseError) { Searchable::ValueParser.parse(">86400", :datetime) }
      assert_raises(Searchable::ValueParser::ParseError) { Searchable::ValueParser.parse("30", :datetime) }
      assert_raises(Searchable::ValueParser::ParseError) { Searchable::ValueParser.parse("-30", :datetime) }
      assert_raises(Searchable::ValueParser::ParseError) { Searchable::ValueParser.parse("11.05", :datetime) }
      assert_raises(Searchable::ValueParser::ParseError) { Searchable::ValueParser.parse("2021-11-05..20211106", :datetime) }
      assert_raises(Searchable::ValueParser::ParseError) { Searchable::ValueParser.parse("2021-11-05,20211106", :datetime) }

      assert_equal([:eq, Time.zone.parse("2021-11-05 12:00")], Searchable::ValueParser.parse("20211105T120000", :datetime))
      assert_equal([:between, Time.zone.parse("2021-11-05").all_day], Searchable::ValueParser.parse("20211105", :date))
    end

    should "parse ages for type :datetime" do
      freeze_time do
        assert_equal([:gt, 1.week.ago], Searchable::ValueParser.parse("<1w", :datetime))
        assert_equal([:lt, 36.hours.ago], Searchable::ValueParser.parse(">1d12h", :datetime))
        assert_equal([:between, (2.days.ago..1.day.ago)], Searchable::ValueParser.parse("1d..2d", :datetime))
        assert_equal([:between, 1.week.ago.all_day], Searchable::ValueParser.parse(" 1w ", :datetime))
        assert_equal([:union, [[:lt, 1.week.ago], [:eq, nil]]], Searchable::ValueParser.parse(">1w,none", :datetime))
        assert_equal([:gt, 90.seconds.ago], Searchable::ValueParser.parse("<1m30", :datetime))
        assert_equal([:union, [[:gt, 1.week.ago], [:lt, Time.zone.parse("2021-11-05")]]], Searchable::ValueParser.parse("<1w,<2021-11-05", :datetime))
      end

      assert_equal([:lt, Time.utc(2026, 2, 1, 1, 23, 44)], Searchable::ValueParser.parse("<20260201T012344Z", :datetime))
      assert_raises(Searchable::ValueParser::ParseError) { Searchable::ValueParser.parse("<5x", :datetime) }
      assert_raises(Searchable::ValueParser::ParseError) { Searchable::ValueParser.parse("1w..2021-11-05", :datetime) }
    end

    should "use whole days in the current time zone" do
      Time.use_zone("Asia/Tokyo") do
        assert_equal([:between, (Time.utc(2026, 10, 31, 15)...Time.utc(2026, 11, 21, 15))], Searchable::ValueParser.parse("2026-11-01..2026-11-21", :date))
        assert_equal([:lt, Time.utc(2026, 11, 21, 15)], Searchable::ValueParser.parse("<=2026-11-21", :date))
        assert_equal([:gteq, Time.utc(2026, 11, 21, 15)], Searchable::ValueParser.parse(">2026-11-21", :date))
      end
    end

    should "end the day at the next midnight across a DST change" do
      Time.use_zone("America/New_York") do
        assert_equal([:between, (Time.utc(2026, 11, 1, 4)...Time.utc(2026, 11, 2, 5))], Searchable::ValueParser.parse("2026-11-01..2026-11-01", :date))
      end

      # Midnight doesn't exist on Sept 6, 2026 in Santiago, because DST starts at 00:00.
      Time.use_zone("America/Santiago") do
        assert_equal([:lt, Time.utc(2026, 9, 6, 4)], Searchable::ValueParser.parse("<=2026-09-05", :date))
        assert_equal([:lt, Time.utc(2026, 9, 7, 3)], Searchable::ValueParser.parse("<=2026-09-06", :date))
        assert_equal([:gteq, Time.utc(2026, 9, 7, 3)], Searchable::ValueParser.parse(">2026-09-06", :date))
      end
    end

    should "raise ParseError for invalid or overlong dates" do
      assert_raises(Searchable::ValueParser::ParseError) { Searchable::ValueParser.parse("<=foo", :date) }
      assert_raises(Searchable::ValueParser::ParseError) { Searchable::ValueParser.parse(">2026-13-01", :date) }
      assert_raises(Searchable::ValueParser::ParseError) { Searchable::ValueParser.parse("2026-11-01..foo", :date) }
      assert_raises(Searchable::ValueParser::ParseError) { Searchable::ValueParser.parse("<=2026-11-0100000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000", :date) }
      assert_raises(Searchable::ValueParser::ParseError) { Searchable::ValueParser.parse("2026-11-01..2026-11-0100000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000", :date) }
    end

    should "parse the supported date formats" do
      day = [:between, Time.zone.parse("2021-01-05").all_day]

      assert_equal(day, Searchable::ValueParser.parse("2021-01-05", :date))
      assert_equal(day, Searchable::ValueParser.parse("2021-1-5", :date))
      assert_equal(day, Searchable::ValueParser.parse("2021/01/05", :date))
      assert_equal(day, Searchable::ValueParser.parse("2021.01.05", :date))
      assert_equal(day, Searchable::ValueParser.parse("20210105", :date))
      assert_equal(day, Searchable::ValueParser.parse("5/1/2021", :date))
      assert_equal(day, Searchable::ValueParser.parse("05-01-2021", :date))
      assert_equal(day, Searchable::ValueParser.parse("5.1.2021", :date))
    end

    should "parse the supported time formats" do
      time = Time.utc(2021, 1, 5, 10)

      assert_equal([:eq, time], Searchable::ValueParser.parse("2021-01-05T10:00Z", :datetime))
      assert_equal([:eq, time], Searchable::ValueParser.parse("2021-01-05T10:00:00Z", :datetime))
      assert_equal([:eq, time], Searchable::ValueParser.parse("2021-01-05T10:00:00UTC", :datetime))
      assert_equal([:eq, time], Searchable::ValueParser.parse("2021-01-05T05:00:00-05:00", :datetime))
      assert_equal([:eq, time], Searchable::ValueParser.parse("2021-01-05T05:00:00-0500", :datetime))
      assert_equal([:eq, time], Searchable::ValueParser.parse("2021-01-05T10:00:00+00", :datetime))
      assert_equal([:eq, time], Searchable::ValueParser.parse("20210105T100000Z", :datetime))
      assert_equal([:eq, time], Searchable::ValueParser.parse("2021/1/5T10:00Z", :datetime))
      assert_equal([:eq, time + 0.123456r], Searchable::ValueParser.parse("2021-01-05T10:00:00.123456Z", :datetime))
    end

    should "raise ParseError for text that isn't in a supported date format" do
      assert_equal("'monday' is not a valid date. Use the format YYYY-MM-DD", assert_raises(Searchable::ValueParser::ParseError) { Searchable::ValueParser.parse("monday", :date) }.message)
      assert_raises(Searchable::ValueParser::ParseError) { Searchable::ValueParser.parse("jan", :date) }
      assert_raises(Searchable::ValueParser::ParseError) { Searchable::ValueParser.parse("10", :date) }
      assert_raises(Searchable::ValueParser::ParseError) { Searchable::ValueParser.parse("21-01-05", :date) }
      assert_raises(Searchable::ValueParser::ParseError) { Searchable::ValueParser.parse("2021-W01-1", :date) }
      assert_raises(Searchable::ValueParser::ParseError) { Searchable::ValueParser.parse("2021.01-05", :date) }
      assert_raises(Searchable::ValueParser::ParseError) { Searchable::ValueParser.parse("5-1/2021", :date) }
      assert_raises(Searchable::ValueParser::ParseError) { Searchable::ValueParser.parse("2021-01-05foo", :date) }
      assert_raises(Searchable::ValueParser::ParseError) { Searchable::ValueParser.parse("foo2021-01-05", :date) }
      assert_raises(Searchable::ValueParser::ParseError) { Searchable::ValueParser.parse(">2021-01-05\nfoo", :date) }
      assert_raises(Searchable::ValueParser::ParseError) { Searchable::ValueParser.parse("2021-01-05T10:00foo", :datetime) }
      assert_raises(Searchable::ValueParser::ParseError) { Searchable::ValueParser.parse("2021-01-05T10", :datetime) }
      assert_raises(Searchable::ValueParser::ParseError) { Searchable::ValueParser.parse("20210105T1000+09:00", :datetime) }
    end

    should "raise ParseError for time zone offsets that are out of range" do
      assert_raises(Searchable::ValueParser::ParseError) { Searchable::ValueParser.parse("2021-01-05 10:00 +99:99", :datetime) }
      assert_raises(Searchable::ValueParser::ParseError) { Searchable::ValueParser.parse("2021-01-05T10:00+24:00", :datetime) }
      assert_raises(Searchable::ValueParser::ParseError) { Searchable::ValueParser.parse("2021-01-05T10:00+05:60", :datetime) }
      assert_raises(Searchable::ValueParser::ParseError) { Searchable::ValueParser.parse("20210105T1000+2400", :datetime) }
    end

    should "not change :age ranges" do
      travel_to(Time.zone.parse("2026-11-28 12:00")) do
        assert_equal([:gt, 1.week.ago], Searchable::ValueParser.parse("<1w", :age))
        assert_equal([:between, (2.weeks.ago..1.week.ago)], Searchable::ValueParser.parse("1w..2w", :age))
      end
    end
  end

  context "Searchable::ValueParser.parse with numbers that are too large" do
    should "raise ParseError" do
      assert_raises(Searchable::ValueParser::ParseError) { Searchable::ValueParser.parse("9" * 400, :filesize) }
      assert_raises(Searchable::ValueParser::ParseError) { Searchable::ValueParser.parse("<#{"9" * 400}mb", :filesize) }
      assert_raises(Searchable::ValueParser::ParseError) { Searchable::ValueParser.parse("9" * 400, :age) }
    end
  end

  context "Searchable::ValueParser.parse with type :integer" do
    should "parse numbers with leading zeros as decimal" do
      assert_equal([:eq, 10], Searchable::ValueParser.parse("010"))
      assert_equal([:eq, 8], Searchable::ValueParser.parse("08"))
      assert_equal([:eq, -10], Searchable::ValueParser.parse("-010"))
      assert_equal([:gt, 10], Searchable::ValueParser.parse(">010"))
      assert_equal([:between, (8..10)], Searchable::ValueParser.parse("08..010"))
      assert_equal([:in, [8, 10]], Searchable::ValueParser.parse("08,010"))
    end

    should "raise ParseError for numbers that aren't decimal" do
      assert_raises(Searchable::ValueParser::ParseError) { Searchable::ValueParser.parse("0x1f") }
      assert_raises(Searchable::ValueParser::ParseError) { Searchable::ValueParser.parse("0b11") }
      assert_raises(Searchable::ValueParser::ParseError) { Searchable::ValueParser.parse("0o17") }
    end
  end
end
