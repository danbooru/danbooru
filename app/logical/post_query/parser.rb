# frozen_string_literal: true

# A PostQuery::Parser parses a search string into a PostQuery::AST.
#
# @example
#
#   ast = PostQuery.new("1girl or 1boy").parse
#
# Grammar:
#
# root          = or_clause [root]
# or_clause     = and_clause "or" or_clause
#               | and_clause
# and_clause    = factor_list "and" and_clause
#               | factor_list
# factor_list   = factor [factor_list]
# factor        = "-" expr
#               | "~" expr
#               | expr
# expr          = "(" or_clause ")" | term
# term          = metatag | tag | wildcard
# metatag       = metatag_name ":" quoted_string
# metatag_name  = "user" | "fav" | "pool" | "order" | ...
# quoted_string = '"' /[^"]+/ '"'
#               | "'" /[^']+/ "'"
# tag           = /[^ *]+/
# wildcard      = /[^ ]+/

class PostQuery
  class Parser
    extend Memoist

    MAX_NESTING_DEPTH = 5
    MAX_TERMS = 200

    # Matches a metatag name. Metatag names can only contain ASCII letters, numbers, and underscores. Don't use /i, because then
    # Unicode characters that case fold to ASCII letters would match too (e.g. 'ſ' (U+017F LATIN SMALL LETTER LONG S) matches 's').
    METATAG_NAME_REGEX = /\A([a-zA-Z0-9_]+):/

    attr_reader :parser, :metatags, :term_count

    delegate :error, :rest, :eos?, :accept, :expect, :rewind, :zero_or_more, :one_or_more, :one_of, to: :parser

    # @rbs input: String -- The search string to parse.
    # @rbs max_terms: Integer -- The maximum number of terms (tags, metatags, wildcards) allowed in the search.
    # @rbs max_nesting_depth: Integer -- The maximum number of nested parentheses allowed (e.g. "(((((a)))))" has a
    #   depth of 5)
    # @rbs metatags: Array[String] -- The list of metatags supported by the query.
    def initialize(input, max_terms: MAX_TERMS, max_nesting_depth: MAX_NESTING_DEPTH, metatags: [])
      @parser = StringParser.new(input, state: 0) # 0 is the initial number of unclosed parens.
      @term_count = 0
      @max_terms = max_terms
      @max_nesting_depth = max_nesting_depth
      @metatags = metatags
    end

    # Parse a search and return the AST.
    #
    # @rbs string: String -- The search string to parse.
    # @rbs return: PostQuery::AST -- The AST of the parsed search.
    def self.parse(string, **options)
      new(string, **options).parse
    end

    concerning :ParserMethods do
      # Parse the search and return the AST, or return a search that matches nothing if the parse failed.
      #
      # @rbs return: PostQuery::AST -- The AST of the parsed search.
      def parse(**options)
        parse!(**options)
      rescue StringParser::Error
        AST.none
      end

      # Parse the search and return the AST, or raise an error if the parse failed.
      #
      # @rbs return: PostQuery::AST -- The AST of the parsed search.
      def parse!
        ast = root
        error("Unexpected EOS (rest: '#{rest}')") unless eos?
        error("Unclosed parentheses (#{unclosed_parens})") unless unclosed_parens == 0
        ast
      end

      private

      # root = or_clause [root]
      def root
        a = zero_or_more { or_clause }
        space

        if a.empty?
          AST.all
        elsif a.size == 1
          a.first
        else
          AST.new(:and, a)
        end
      end

      # or_clause = and_clause ("or" and_clause)*
      def or_clause
        terms = [and_clause]

        loop do
          space
          break unless accept(/or[[:space:]]+/i)

          terms << and_clause
        end

        terms.one? ? terms.first : AST.new(:or, terms)
      end

      # and_clause = factor_list ("and" factor_list)*
      def and_clause
        terms = [factor_list]

        loop do
          space
          break unless accept(/and[[:space:]]+/i)

          terms << factor_list
        end

        terms.one? ? terms.first : AST.new(:and, terms)
      end

      # factor_list = factor [factor_list]
      def factor_list
        a = one_or_more { factor }
        AST.new(:and, a)
      end

      # factor = "-" expr | "~" expr | expr
      def factor
        space

        if accept("-")
          AST.not(expr)
        elsif accept("~")
          AST.opt(expr)
        else
          expr
        end
      end

      # expr = "(" or_clause ")" | term
      def expr
        space

        if accept("(")
          self.unclosed_parens += 1
          error("Too many parentheses (max: #{@max_nesting_depth})") if unclosed_parens > @max_nesting_depth
          a = or_clause
          expect(")")
          self.unclosed_parens -= 1
          a
        else
          term
        end
      end

      # term = metatag | tag | wildcard
      def term
        term = one_of [
          method(:tag),
          method(:metatag),
          method(:wildcard),
        ]

        @term_count += 1
        error("Too many terms (max: #{@max_terms})") if @term_count > @max_terms

        term
      end

      # metatag = metatag_name ":" quoted_string
      # metatag_name = "user" | "fav" | "pool" | "order" | ...
      def metatag
        name = expect(METATAG_NAME_REGEX).delete_suffix(":")
        error { "Unknown metatag: #{name}" } unless name.downcase.in?(metatags)
        quoted, value = quoted_string

        AST.metatag(name, value, quoted)
      end

      def quoted_string
        if accept('"')
          a = accept(/([^"\\]|\\.)*/).gsub('\"', '"') # handle backslash escaped quotes; leave other backslash escapes (e.g. \*) alone
          expect('"')
          [true, a]
        elsif accept("'")
          a = accept(/([^'\\]|\\.)*/).gsub("\\'", "'") # handle backslash escaped quotes; leave other backslash escapes (e.g. \*) alone
          expect("'")
          [true, a]
        else
          a = string(/(\\[[:space:]]|[^[:space:]])*/).gsub(/\\[[:space:]]/, " ") # handle backslash escaped spaces
          [false, a]
        end
      end

      # A wildcard is a string that contains a '*' character and that begins with a nonspace, non-')', non-'~', or non-'-' character, followed by nonspace characters.
      def wildcard
        t = string(/(?=[^[:space:]]*\*)[^[:space:])~-][^[:space:]]*/, skip_balanced_parens: true)
        error("Invalid tag name: #{t}") if t[METATAG_NAME_REGEX, 1]&.downcase&.in?(metatags)
        space
        AST.wildcard(t)
      end

      # A tag is a string that begins with a nonspace, non-')', non-'~', or non-'-' character, followed by nonspace characters.
      def tag
        t = string(/[^[:space:])~-][^[:space:]]*/, skip_balanced_parens: true)
        error("Invalid tag name: #{t}") if t.downcase.in?(%w[and or]) || t.include?("*") || t[METATAG_NAME_REGEX, 1]&.downcase&.in?(metatags)
        space
        AST.tag(t)
      end

      def string(pattern, skip_balanced_parens: false)
        str = expect(pattern)

        # XXX: Now put back any trailing right parens we mistakenly consumed.
        n = unclosed_parens
        while n > 0 && str.ends_with?(")")
          break if skip_balanced_parens && (str.has_balanced_parens? || str.in?(Tag::PERMITTED_UNBALANCED_TAGS))
          str.chop!
          rewind
          n -= 1
        end

        str
      end

      def space
        expect(/[[:space:]]*/)
      end
    end

    # The current number of '(' characters without a matching ')'. Used for
    # determining whether a trailing ')' is part of a tag or not.
    private def unclosed_parens
      parser.state
    end

    private def unclosed_parens=(n)
      parser.state = n
    end

    memoize :parse, :parse!
  end
end
