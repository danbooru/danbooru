# frozen_string_literal: true

require_relative "../../app/logical/danbooru"
require_relative "../../app/logical/danbooru/enumerable"

module Danbooru
  module Extensions
    # @rbs module-self: ::String
    module String
      # https://invisible-characters.com
      # https://character.construction/blanks
      # https://www.unicode.org/review/pr-5.html (5.22 Default Ignorable Code Points)
      # https://en.wikipedia.org/wiki/Whitespace_character
      #
      # [[:space:]] = https://codepoints.net/search?gc[]=Z (Space_Separator | Line_Separator | Paragraph_Separator | U+0009 | U+000A | U+000B | U+000C | U+000D | U+0085)
      # \p{di} = https://codepoints.net/search?DI=1 (Default_Ignorable_Code_Point)
      # \u2800 = https://codepoints.net/U+2800 (BRAILLE PATTERN BLANK)
      INVISIBLE_REGEX = /\A[[:space:]\p{di}\u2800]*\z/

      # Returns true if the string consists entirely of invisible characters. Like `#blank?`, but includes control
      # characters and certain other invisible Unicode characters that aren't classified as spaces.
      def invisible? #: bool
        match?(INVISIBLE_REGEX)
      end

      def to_escaped_for_sql_like #: ::String
        gsub(/%|_|\*|\\\*|\\\\|\\/) do |str|
          case str
          when "%"    then '\%'
          when "_"    then '\_'
          when "*"    then "%"
          when '\*'   then "*"
          when "\\\\" then "\\\\"
          when "\\"   then "\\\\"
          end
        end
      end

      # escape \ and * characters so that they're treated literally in LIKE searches.
      def escape_wildcards #: ::String
        gsub("\\", "\\\\\\").gsub("*", '\*')
      end

      def to_escaped_for_tsquery_split #: ::String
        scan(/\S+/).map(&:to_escaped_for_tsquery).join(" & ")
      end

      def to_escaped_for_tsquery #: ::String
        # bad backslash escape; WikiPage.other_names_match('\\(^o^)/')
        "'#{gsub(/\0/, "").gsub("'", '\0\0').gsub("\\", '\0\0\0\0')}'"
      end

      def truthy? #: bool
        match?(/\A(true|t|yes|y|on|1)\z/i)
      end

      def falsy? #: bool
        match?(/\A(false|f|no|n|off|0)\z/i)
      end

      # Do a case-insensitive wildcard match against `pattern`. The `*` character is treated as a wildcard, `\*` is
      # treated as a literal `*`, and `\\` is treated as a literal `\`. Patterns without `*` are matched literally, like
      # in `where_like`.
      #: (::String pattern) -> bool
      def ilike?(pattern)
        return casecmp?(pattern) unless pattern.include?("*")

        # 'a\**\\b' => /\Aa\*.*\\b\z/
        regex = pattern.gsub(/\\\*|\\\\?|\*+|[^\\*]+/) do |str|
          case str
          when '\*' then '\*'
          when "\\\\", "\\" then "\\\\"
          when /\A\*+\z/ then ".*"
          else Regexp.escape(str)
          end
        end

        match?(/\A#{regex}\z/mi)
      end

      # Normalize horizontal and vertical whitespace characters, and strip zero-width space characters.
      #
      # https://en.wikipedia.org/wiki/Whitespace_character
      #: (?eol: ::String) -> ::String
      def normalize_whitespace(eol: "\n")
        strip_zwsp.normalize_spaces.normalize_eol(eol)
      end

      # Strip various zero-width space characters. Zero-width joiner (200D) is allowed because it's used in emoji.
      def strip_zwsp #: ::String
        gsub(/[\u180E\u200B\u200C\u2060\uFEFF]/, "")
      end

      # Normalize various horizontal space characters to ASCII space.
      def normalize_spaces #: ::String
        gsub(/\p{Zs}|\t/, " ")
      end

      # Normalize various line ending characters to LF.
      #: (?::String eol) -> ::String
      def normalize_eol(eol = "\n")
        gsub(/\r?\n|\r|\v|\f|\u0085|\u2028|\u2029/, eol)
      end

      # Capitalize every word in the string. Like `titleize`, but doesn't remove underscores, apply inflection rules, or strip the `_id` suffix.
      def startcase #: ::String
        gsub(/(?<![a-z'])([a-z]+)/i, &:capitalize)
      end

      # Parse a JSON string into a Ruby object.
      #
      # @rbs return: untyped -- The JSON object, or nil if the string was blank or there was a syntax error.
      def parse_json
        Danbooru::JSON.parse(self)
      end

      # A YYYY-MM-DD date, optionally followed by a time and time zone, which are ignored. Examples:
      #
      #   2020-01-02, 2020-1-2, 2020-01-02 12:00, 2020-01-02 1:00:00, 2020-01-02T12:00:00.123Z, 2020-01-02 12:00:00 -0500
      DATE_REGEX = /\A[[:space:]]*(\d{4})-(\d{1,2})-(\d{1,2})(?:[T ](?:[01]?\d|2[0-3]):[0-5]\d(?::[0-5]\d(?:\.\d+)?)?(?: ?(?:Z|[+-]\d{2}:?\d{2}))?)?[[:space:]]*\z/

      # Parse a date like "2020-01-02", "2020-1-2", or "2020-01-02 12:00". The time is ignored. Raises Date::Error if the
      # string isn't a valid date.
      def parse_date! #: Date
        year, month, day = match(DATE_REGEX)&.captures&.map(&:to_i)
        raise Date::Error, "#{truncate(100)} is not a valid date" unless year && Date.valid_date?(year, month, day)

        Date.new(year, month, day)
      end

      # Parse a string containing HTML into a HTML object. Returns an empty fragment if the HTML is nested too
      # deeply, or an element has too many attributes.
      #
      # @rbs max_errors: Integer -- The max number of parse errors to record, or -1 for no limit.
      # @rbs max_tree_depth: Integer -- The max depth of the HTML tree, or -1 for no limit.
      # @rbs return: Nokogiri::HTML5::DocumentFragment -- The HTML object.
      def parse_html(max_errors: -1, max_tree_depth: Nokogiri::Gumbo::DEFAULT_MAX_TREE_DEPTH)
        Nokogiri::HTML5.fragment(self, max_errors:, max_tree_depth:)
      rescue ArgumentError => e
        raise unless e.message.match?(/Document tree depth limit exceeded|Attributes per element limit exceeded/)

        Nokogiri::HTML5.fragment("")
      end

      # True if the string contains only balanced parentheses; false if the string contains unbalanced parentheses.
      #
      #: (?::String open, ?::String close) -> bool
      def has_balanced_parens?(open = "(", close = ")")
        parens = 0

        chars.each do |char|
          if char == open
            parens += 1
          elsif char == close
            parens -= 1
            return false if parens < 0
          end
        end

        parens == 0
      end
    end
  end
end

# @rbs skip -- RBS rejects String including a module whose self type is String. See sig/core_extensions.rbs.
class String
  include Danbooru::Extensions::String
end

# @rbs skip -- Steep sees this as a non-generic Enumerable. parallel_map is declared in sig/core_extensions.rbs.
module Enumerable
  include Danbooru::Enumerable
end

module MimeNegotationExtension
  # Ignore all file extensions except for .html, .js, .json, and .xml when
  # parsing the file extension from the URL. Needed for wiki pages (e.g.
  # /wiki_pages/rnd.jpg).
  private def format_from_path_extension
    mime = super

    if mime&.symbol.in?(%i[html js json xml])
      mime
    else
      nil
    end
  end
end

ActionDispatch::Http::MimeNegotiation.prepend(MimeNegotationExtension)

# Make Symbol#to_s return a frozen string. This reduces allocations, but may be
# incompatible with some libraries.
#
# https://bugs.ruby-lang.org/issues/16150
# https://github.com/Shopify/symbol-fstring
Symbol.alias_method(:to_s, :name)
