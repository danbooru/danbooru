# frozen_string_literal: true

# A PostQuery::AST is an abstract syntax tree representing a search parsed by
# `PostQuery::Parser#parse`. It has methods for printing, manipulating, and
# simpifying ASTs returned by the parser.
#
# There are nine AST node types:
#
# * :all (representing the search that returns everything, aka the empty search)
# * :none (representing the search that returns nothing)
# * :tag (a single tag)
# * :metatag (a metatag with a name and value)
# * :wildcard (a wildcard tag, e.g. `blue_*`)
# * :and (an n-ary AND clause)
# * :or (an n-nary OR clause)
# * :not (a unary NOT clause)
# * :opt (the unary `~`, or 'optional' operator)
#
# The AST returned by the parser is normally rewritten with `#to_nnf` before it's used. This is for several reasons:
#
# * To replace the `~` operator with `or` clauses.
# * To remove redundant `and` and `or` nodes.
# * To remove double negations and push negations down to the leaves (negation normal form).
# * To sort the AST into alphabetical order.
#
# @example
#
#   PostQuery::AST.new(:or, [PostQuery::AST.new(:tag, "1girl"), PostQuery::AST.new(:metatag, "rating", "s")]).to_sexp
#   => "(or 1girl rating:s)"
#
#   PostQuery::Parser.parse("cat_girl or (cat_ears tail)").to_sexp
#   => "(or (and cat_girl) (and (and cat_ears tail)))"
#
#   PostQuery::Parser.parse("cat_girl or (cat_ears tail)").to_nnf.to_sexp
#   => "(or (and cat_ears tail) cat_girl)"

class PostQuery
  class AST
    extend Memoist
    include Comparable
    include Enumerable #[AST]

    attr_reader :type, :args, :parent
    protected attr_writer :parent
    delegate :all?, :none?, :and?, :or?, :not?, :opt?, :tag?, :metatag?, :wildcard?, to: :inquirer

    # Create an AST node.
    #
    # @rbs type: Symbol -- The type of the AST node.
    # @rbs args: Array[untyped] -- The arguments for the node (either a list of child nodes for
    #   AND/OR/NOT/OPT nodes, or the name and/or value for tag, metatag, or wildcard nodes).
    def initialize(type, args)
      @type = type
      @parent = nil

      if term?
        @args = args
      else
        @args = args.deep_dup
        @args.each { it.parent = self }
      end
    end

    concerning :ConstructorMethods do
      class_methods do
        def all
          AST.new(:all, [])
        end

        def none
          AST.new(:none, [])
        end

        def not(ast)
          AST.new(:not, [ast])
        end

        def opt(ast)
          AST.new(:opt, [ast])
        end

        def tag(name)
          AST.new(:tag, [name.downcase])
        end

        def wildcard(name)
          AST.new(:wildcard, [name.downcase])
        end

        def metatag(name, value, quoted = false)
          name = name.downcase
          name = name.singularize + "_count" if name.in?(PostQueryBuilder::COUNT_METATAG_SYNONYMS)

          if name == "order"
            value = value.to_s.downcase(:ascii)
            attribute, direction, _tail = value.partition(/_(asc|desc)\z/i)
            if attribute.in?(PostQueryBuilder::COUNT_METATAG_SYNONYMS)
              value = attribute.singularize + "_count" + direction
            end
          end

          AST.new(:metatag, [name, value, quoted])
        end
      end

      def &(other)
        AST.new(:and, [self, other])
      end

      def |(other)
        AST.new(:or, [self, other])
      end

      def ~
        AST.new(:opt, [self])
      end

      def -@
        AST.new(:not, [self])
      end

      # Create an AST node.
      def node(type, *args)
        AST.new(type, args)
      end
    end

    concerning :SimplificationMethods do
      # Convert the AST to negation normal form: `~` operators are replaced with `or` clauses, redundant `and` and `or`
      # nodes are removed, double negations are removed, and negations are pushed down to the leaves, so that `not`
      # nodes only contain tags, metatags or wildcards. The result is sorted into alphabetical order.
      #
      # This doesn't distribute `or` over `and` (that is, it doesn't convert to conjunctive normal form), because that
      # can take exponential time and space: an OR of N ANDs expands into 2^N clauses.
      #
      # @rbs return: AST -- A new AST in negation normal form.
      def to_nnf
        rewrite_opts.simplify.sort
      end

      # Rewrite the `~` operator to `or` clauses.
      #
      # @rbs return: AST -- A new AST with `:opt` nodes replaced with `:or` nodes.
      def rewrite_opts
        rewrite do |ast|
          # ... ~A ~B ... = ... (or A B) ...
          # ... ~A ... = ... (or A) ... = ... A ...
          if ast.children.any?(&:opt?)
            opts, non_opts = ast.children.partition(&:opt?)
            or_node = node(:or, *opts.flat_map(&:children))
            node(ast.type, or_node, *non_opts)
          else
            ast
          end
        end
      end

      # Simplify the AST by eliminating unnecessary AND and OR nodes, removing double negations, and pushing negations down to the leaves.
      #
      # @rbs return: AST -- A new simplified AST.
      def simplify
        repeat_until_unchanged do |ast|
          ast.trim_once.simplify_once
        end
      end

      # Simplify the AST once in a single top-down pass by applying the double negation law and DeMorgan's law.
      #
      # @rbs return: AST -- A new simplified AST
      def simplify_once
        rewrite do |ast|
          case ast

          # Double negation: -(-A) = A
          in [:not, [:not, a]]
            a

          # DeMorgan's law: -(A and B) = -A or -B
          in [:not, [:and, *children]]
            node(:or, *children.map { node(:not, it) })

          # DeMorgan's law: -(A or B) = -A and -B
          in [:not, [:or, *children]]
            node(:and, *children.map { node(:not, it) })

          # Distributive law: A or (B and C) = (A or B) and (A or C)
          # (or A (and B C ...) ... = (and (or A B ...) (or A C ...) ...
          # in [:or, *children] if children.any?(&:and?)
          #   ands, non_ands = children.partition(&:and?)
          #   first_and, rest = ands.first, ands[1..] + non_ands
          #   node(:and, *first_and.children.map { node(:or, it, *rest) })

          else
            ast
          end
        end
      end

      # Trim the AST by eliminating redundant AND and OR clauses.
      def trim
        repeat_until_unchanged(&:trim_once)
      end

      def trim_once
        rewrite do |ast|
          case ast

          # (and A) = A; (or A) = A
          in :and | :or, a
            a

          # Associative law: (and (and A B) C) = (and A B C)
          in :and, *children
            node(:and, *children.flat_map { it.and? ? it.children : it })

          # Associative law: (or (or A B) C) = (or A B C)
          in :or, *children
            node(:or, *children.flat_map { it.or? ? it.children : it })

          else
            ast
          end
        end
      end

      # Sort the AST into alphabetical order.
      def sort
        if children.present?
          node(type, *children.map(&:sort).sort)
        else
          self
        end
      end
    end

    concerning :OutputMethods do
      def to_s
        to_infix
      end

      def inspect
        to_sexp
      end

      # Display the AST as an S-expression.
      def to_sexp
        case self
        in [:all]
          "all"
        in [:none]
          "none"
        in [:tag, name]
          name
        in [:metatag, name, value, quoted]
          "#{name}:#{quoted_value}"
        in [:wildcard, name]
          "(wildcard #{name})"
        in [type, *args]
          "(#{type} #{args.map(&:to_sexp).join(" ")})"
        end
      end

      # Display the AST in infix notation.
      def to_infix
        case self
        in [:all]
          ""
        in [:none]
          "none"
        in [:wildcard, name]
          name
        in [:tag, name]
          name
        in [:metatag, name, value, quoted]
          "#{name}:#{quoted_value}"
        in :not, child
          child.term? ? "-#{child.to_infix}" : "-(#{child.to_infix})"
        in :opt, child
          child.term? ? "~#{child.to_infix}" : "~(#{child.to_infix})"
        in :and, *children
          children.map { it.children.many? ? "(#{it.to_infix})" : it.to_infix }.join(" ")
        in :or, *children
          children.map { it.children.many? ? "(#{it.to_infix})" : it.to_infix }.join(" or ")
        end
      end

      # Display the search in "pretty" form, with capitalized tags.
      def to_pretty_string
        case self
        in [:all]
          ""
        in [:none]
          "none"
        in [:wildcard, name]
          name
        in [:tag, name]
          name.tr("_", " ").startcase
        in [:metatag, name, value, quoted]
          "#{name}:#{quoted_value}"
        in :not, child
          child.term? ? "-#{child.to_pretty_string}" : "-(#{child.to_pretty_string})"
        in :opt, child
          child.term? ? "~#{child.to_pretty_string}" : "~(#{child.to_pretty_string})"
        in :and, *children
          children.map { it.children.many? ? "(#{it.to_pretty_string})" : it.to_pretty_string }.to_sentence
        in :or, *children
          children.map { it.children.many? ? "(#{it.to_pretty_string})" : it.to_pretty_string }.to_sentence(two_words_connector: " or ", last_word_connector: ", or ")
        end
      end

      # Convert the AST to a series of nested arrays.
      def to_tree
        if term?
          [type, *args]
        else
          [type, *args.map(&:to_tree)]
        end
      end
    end

    concerning :TraversalMethods do
      # Traverse the AST in depth-first left-to-right order, calling the block on each
      # node and passing it the current node and the results from visiting each subtree.
      def visit(&block)
        return enum_for(:visit) unless block_given?

        results = children.map { it.visit(&block) }
        yield self, *results
      end

      # Traverse the AST in depth-first left-to-right order, calling the block on each node.
      #
      #: () ?{ (AST) -> void } -> (self | Enumerator[AST, self])
      def each(&block)
        return enum_for(:each) unless block_given?
        visit { |node| yield node }
        self
      end

      # Rewrite the AST by calling the block on each node and replacing the node with the result.
      def rewrite(&block)
        ast = yield self

        if ast.children.any?
          node(ast.type, *ast.children.map { it.rewrite(&block) } )
        else
          ast
        end
      end

      # Replace tags according to a hash mapping old tag names to new tag names.
      #
      # @rbs replacements: Hash[String, String] -- A hash mapping old tag names to new tag names.
      # @rbs return: AST -- A new AST with the tags replaced.
      def replace_tags(replacements)
        rewrite do |node|
          if node.tag? && replacements.key?(node.name)
            node(:tag, replacements[node.name])
          else
            node
          end
        end
      end

      # Call the block on the AST repeatedly until the output stops changing.
      #
      # `ast.repeat_until_unchanged(&:trim)` is like doing `ast.trim.trim.trim...`
      # until the AST can't be trimmed any more.
      def repeat_until_unchanged(&block)
        old = nil
        new = self

        until new == old
          old = new
          new = yield old
        end

        new
      end
    end

    concerning :UtilityMethods do
      # A flat list of all the nodes in the AST, in depth-first left-to-right order.
      def nodes #: Array[AST]
        each.map
      end

      # A list of all unique tag nodes in the AST.
      def tags #: Array[AST]
        nodes.select(&:tag?).uniq.sort
      end

      # A list of all unique metatag nodes in the AST.
      def metatags #: Array[AST]
        nodes.select(&:metatag?).uniq.sort
      end

      # A list of all unique wildcard nodes in the AST.
      def wildcards #: Array[AST]
        nodes.select(&:wildcard?).uniq.sort
      end

      # The names of all unique tags in the AST.
      def tag_names #: Array[String]
        tags.map(&:name)
      end

      # The names of all tags that are explicitly searched for.
      def searched_tag_names #: Array[String]
        tags.reject { |tag| tag.parent&.not? }.map(&:name)
      end

      # The list of all parent nodes of this node.
      def parents #: Array[AST]
        parents = [] #: Array[AST]

        node = self
        until node.parent.nil?
          parents << node.parent
          node = node.parent
        end

        parents
      end

      # True if the AST is a simple node, that is a leaf node with no child nodes.
      def term?
        type.in?(%i[tag metatag wildcard all none])
      end

      # The name of the tag, metatag, or wildcard, if one of these nodes.
      def name #: String?
        args.first if tag? || metatag? || wildcard?
      end

      # The value of the metatag, if a metatag node.
      def value #: String?
        args.second if metatag?
      end

      # True if the metatag's value was enclosed in quotes.
      def quoted? #: bool?
        args.third if metatag?
      end

      # The value of the metatag as a quoted string, if a metatag node.
      def quoted_value #: String?
        return nil unless metatag?

        if quoted? || value.match?(/[[:space:]]/)
          # Escape quotes, and backslashes that would escape a quote. Leave other escapes like `\*` alone.
          #
          # a "b"  => "a \"b\""
          # a b\   => "a b\\"
          # a\" b  => "a\\\" b"
          # a \*   => "a \*"
          escaped = value.gsub(/\\"|\\.|\\\z|"/m) do |str|
            case str
            when '\"' then '\\\\\"'
            when "\\" then "\\\\"
            when '"' then '\"'
            else str
            end
          end

          %{"#{escaped}"}
        else
          value
        end
      end

      # The child nodes, if the node has children.
      def children #: Array[AST]
        term? ? [] : args
      end

      def <=>(other)
        return nil unless other.is_a?(AST)

        if metatag? && other.metatag?
          [name, value, quoted?.to_s] <=> [other.name, other.value, other.quoted?.to_s]
        else
          deconstruct <=> other.deconstruct
        end
      end

      # Deconstruct the node into an array (used for pattern matching).
      def deconstruct
        [type, *args]
      end

      def inquirer
        ActiveSupport::StringInquirer.new(type.to_s)
      end
    end

    memoize :to_nnf, :simplify, :simplify_once, :rewrite_opts, :trim, :trim_once, :sort, :inquirer, :deconstruct, :inspect, :to_sexp, :to_infix, :to_pretty_string, :to_tree, :nodes, :tags, :metatags, :tag_names, :searched_tag_names, :parents
  end
end
