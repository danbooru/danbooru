require "test_helper"

class PostQueryParserTest < ActiveSupport::TestCase
  def assert_parse_equals(expected, input, **options)
    assert_equal(expected, PostQuery::Parser.parse(input, metatags: PostQueryBuilder::METATAGS, **options).to_nnf.to_sexp)
  end

  def to_infix(string)
    PostQuery::Parser.parse(string, metatags: PostQueryBuilder::METATAGS).to_infix
  end

  context "PostQueryParser:" do
    should "parse empty queries correctly" do
      assert_parse_equals("all", "")
      assert_parse_equals("all", " ")
    end

    should "parse basic tags correctly" do
      assert_parse_equals("a", "a")
      assert_parse_equals("a", "A")

      assert_parse_equals(";)", ";)")
      assert_parse_equals("9", "(9)")
    end

    should "parse parentheses correctly" do
      assert_parse_equals("foo_(bar)", "foo_(bar)")
      assert_parse_equals("foo_(bar)", "(foo_(bar))")
      assert_parse_equals("foo_(bar)", "((foo_(bar)))")

      assert_parse_equals("foo_(bar_(baz))", "foo_(bar_(baz))")
      assert_parse_equals("foo_(bar_(baz))", "(foo_(bar_(baz)))")
      assert_parse_equals("foo_(bar_baz))", "(foo_(bar_baz)))")

      assert_parse_equals("(and abc_(def) ghi)", "abc_(def) ghi")
      assert_parse_equals("(and abc_(def) ghi)", "(abc_(def) ghi)")
      assert_parse_equals("(and abc_(def) ghi)", "((abc_(def)) ghi)")

      assert_parse_equals("(and abc def_(ghi))", "abc def_(ghi)")
      assert_parse_equals("(and abc def_(ghi))", "(abc def_(ghi))")
      assert_parse_equals("(and abc def_(ghi))", "(abc (def_(ghi)))")

      assert_parse_equals("(and abc_(def) ghi_(jkl))", "abc_(def) ghi_(jkl)")
      assert_parse_equals("(and abc_(def) ghi_(jkl))", "(abc_(def) ghi_(jkl))")

      assert_parse_equals(":)", ":)")
      assert_parse_equals(":)", "(:))")
      assert_parse_equals("none", "(:)")

      assert_parse_equals("(and :) >:))", "(:) >:))")
      assert_parse_equals("none", "(:) >:)")

      assert_parse_equals("(wildcard *))", "*)")
      assert_parse_equals("(wildcard *)", "(*)")

      assert_parse_equals("(wildcard foo*)", "(foo*)")
      assert_parse_equals("(wildcard foo*))", "foo*)")

      assert_parse_equals("(and bar (wildcard foo*)))", "foo*) bar")
      assert_parse_equals("(and bar (wildcard foo*))", "(foo*) bar")
      assert_parse_equals("(and bar) (wildcard foo*))", "(foo*) bar)")

      assert_parse_equals("(wildcard *_(foo))", "*_(foo)")
      assert_parse_equals("(wildcard *_(foo))", "(*_(foo))")

      assert_parse_equals("(and bar (wildcard *_(foo)))", "(*_(foo) bar)")
      assert_parse_equals("(and bar (wildcard *_(foo)))", "((*_(foo)) bar)")
      assert_parse_equals("(and bar (wildcard *_(foo)))", "(bar *_(foo))")
      assert_parse_equals("(and bar (wildcard *_(foo)))", "(bar (*_(foo)))")

      assert_parse_equals("note:a", "(note:a)")
      assert_parse_equals("note:(a", "(note:(a)")
      assert_parse_equals("note:(a)", "(note:(a))")

      assert_parse_equals("(and note:a note:b)", "(note:a note:b)")
      assert_parse_equals("(and note:a note:b))", "(note:a) note:b)")
      assert_parse_equals('(and note:"a)" note:b)', '(note:"a)" note:b)')
    end

    should "parse basic queries correctly" do
      assert_parse_equals("(and a b)", "a b")
      assert_parse_equals("(or a b)", "a or b")
      assert_parse_equals("(or a b)", "~a ~b")

      assert_parse_equals("(not a)", "-a")
      assert_parse_equals("(and (not b) a)", "a -b")

      assert_parse_equals("fav:a", "fav:a")
      assert_parse_equals("(not fav:a)", "-fav:a")

      assert_parse_equals("(and fav:a fav:b)", "fav:a fav:b")
    end

    should "reject deeply nested queries" do
      assert_parse_equals("none", "(((((a)))))", max_nesting_depth: 4)
      assert_parse_equals("none", "a or (b or (c or (d or (e or (f or g)))))", max_nesting_depth: 4)
      assert_parse_equals("none", "a (b (c (d (e (f g)))))", max_nesting_depth: 4)

      assert_parse_equals("a", "(((((a)))))")
      assert_parse_equals("none", "((((((a))))))")
    end

    should "reject queries with more than 200 terms" do
      terms = ("a001".."a200").to_a

      assert_parse_equals("(or #{terms.join(" ")})", terms.join(" or "))
      assert_parse_equals("none", "#{terms.join(" or ")} or b")
    end

    should "flatten long OR and AND chains without nested recursion" do
      assert_parse_equals("(or #{("a".."z").to_a.join(" ")})", ("a".."z").to_a.join(" or ")) # (a or b or c ...) = (or a b c ...)
      assert_parse_equals("(and #{("a".."z").to_a.join(" ")})", ("a".."z").to_a.join(" and ")) # (a and b and c ...) = (and a b c ...)
    end

    should "reject searches whose total term count exceeds the limit" do
      assert_parse_equals("none", "a b c d", max_terms: 3)
      assert_parse_equals("none", "a* b* c* d*", max_terms: 3)
      assert_parse_equals("none", "id:1 id:2 id:3 id:4", max_terms: 3)
      assert_parse_equals("none", "a or b or c or d", max_terms: 3)
      assert_parse_equals("none", "a or (b or -(id:1 a*))", max_terms: 3)
    end

    should "parse metatags correctly" do
      assert_parse_equals("fav:a", "fav:a")
      assert_parse_equals("user:a", "user:a")
      assert_parse_equals("pool:a", "pool:a")
      assert_parse_equals("order:a", "order:a")
      assert_parse_equals("source:a", "source:a")

      assert_parse_equals("fav:a", "FAV:a")
      assert_parse_equals("fav:A", "fav:A")

      assert_parse_equals("fav:a", "~fav:a")
      assert_parse_equals("(not fav:a)", "-fav:a")

      assert_parse_equals("(and fav:a fav:b)", "fav:a fav:b")
      assert_parse_equals("(or fav:a fav:b)", "~fav:a ~fav:b")
      assert_parse_equals("(or fav:a fav:b)", "fav:a or fav:b")

      assert_parse_equals("fav:a", "(fav:a)")
      assert_parse_equals("fav:(a)", "fav:(a)")
      assert_parse_equals("fav:(a", "(fav:(a)")

      assert_parse_equals('source:"foo bar"', 'source:"foo bar"')
      assert_parse_equals('source:foobar"(', 'source:foobar"(')
      assert_parse_equals("source:", "source:")
      assert_parse_equals('source:""', 'source:""')
      assert_parse_equals('source:"\""', 'source:"\""')
      assert_parse_equals(%q{source:"don't say \"lazy\" okay"}, %q{source:"don't say \"lazy\" okay"})
      assert_parse_equals('(and source:"foo)bar" a)', '(a (source:"foo)bar"))')

      assert_parse_equals('source:"foo bar"', "source:'foo bar'")
      assert_parse_equals("source:foobar'(", "source:foobar'(")
      assert_parse_equals('source:""', "source:''")
      assert_parse_equals('source:"\'"', "source:'\\''")
      assert_parse_equals(%q{source:"don't say \"lazy\" okay"}, %q{source:'don\'t say "lazy" okay'})
      assert_parse_equals('(and source:"foo)bar" a)', "(a (source:'foo)bar'))")

      assert_parse_equals('(and source:"foo bar" baz)', %q{source:foo\ bar baz})
      assert_parse_equals(%q{(and source:"don't say \"lazy\"" blah)}, %q{source:don't\ say\ "lazy" blah})
    end

    should "only have metatag names made of lowercase letters, numbers, and underscores" do
      assert_equal([], (PostQueryBuilder::METATAGS + MediaAssetQuery::METATAGS).grep_v(/\A[a-z0-9_]+\z/))
    end

    should "not parse metatags that only match because of Unicode case folding" do
      # 'ſ' (U+017F LATIN SMALL LETTER LONG S) case folds to 's'.
      ast = PostQuery::Parser.parse("ſcore:>5 ſcore:*", metatags: PostQueryBuilder::METATAGS)

      assert_equal([], ast.metatags)
      assert_equal(["ſcore:>5"], ast.tags.map(&:name))
      assert_equal(["ſcore:*"], ast.wildcards.map(&:name))
    end

    should "parse escaped wildcards in metatags correctly" do
      # backslash-escaping a wildcard outside of quotes works
      assert_parse_equals('source:\*a\*', 'source:\*a\*')
      assert_parse_equals('source:"\* \*"', 'source:\*\ \*')

      # backslash-escaping a wildcard inside quotes should also work, instead of breaking the parse (issue #5286)
      assert_parse_equals('source:"\*a\*"', 'source:"\*a\*"')
      assert_parse_equals('source:"\* \*"', 'source:"\* \*"')
      assert_parse_equals('source:"\*a\*"', "source:'\\*a\\*'")
      assert_parse_equals('source:"\* \*"', "source:'\\* \\*'")
    end

    should "parse escaped backslashes in metatags correctly (issue #5281)" do
      # a backslash before any other character is preserved literally, and a backslash-escaped
      # space lets an unquoted value contain a literal space
      assert_parse_equals('source:"a \b"', 'source:a\ \b')

      # quoting doesn't require escaping spaces, and a lone backslash is preserved literally
      assert_parse_equals('source:"a \b"', 'source:"a \b"')
      assert_parse_equals('source:"a \b"', "source:'a \\b'")

      # a doubled backslash is preserved as two literal backslashes
      assert_parse_equals('source:"a \\\\b"', 'source:"a \\\\b"')
      assert_parse_equals('source:"a \\\\b"', "source:'a \\\\b'")
    end

    should "sort quoted and unquoted metatags the same way regardless of the order they're given in" do
      assert_parse_equals('(and rating:"g" rating:g)', 'rating:g rating:"g"')
      assert_parse_equals('(and rating:"g" rating:g)', 'rating:"g" rating:g')

      assert_parse_equals('(or commentary:"true" commentary:true)', 'commentary:true or commentary:"true"')
      assert_parse_equals('(or commentary:"true" commentary:true)', 'commentary:"true" or commentary:true')

      assert_parse_equals('(and source:"a b" source:"a b")', 'source:a\ b source:"a b"')
      assert_parse_equals('(and source:"a b" source:"a b")', 'source:"a b" source:a\ b')
    end

    should "parse metatag synonyms correctly" do
      assert_parse_equals("comment_count:0", "comments:0")
      assert_parse_equals("deleted_comment_count:0", "deleted_comments:0")
      assert_parse_equals("active_comment_count:0", "active_comments:0")
      assert_parse_equals("note_count:0", "notes:0")
      assert_parse_equals("deleted_note_count:0", "deleted_notes:0")
      assert_parse_equals("active_note_count:0", "active_notes:0")
      assert_parse_equals("flag_count:0", "flags:0")
      assert_parse_equals("child_count:0", "children:0")
      assert_parse_equals("deleted_child_count:0", "deleted_children:0")
      assert_parse_equals("active_child_count:0", "active_children:0")
      assert_parse_equals("pool_count:0", "pools:0")
      assert_parse_equals("deleted_pool_count:0", "deleted_pools:0")
      assert_parse_equals("active_pool_count:0", "active_pools:0")
      assert_parse_equals("series_pool_count:0", "series_pools:0")
      assert_parse_equals("collection_pool_count:0", "collection_pools:0")
      assert_parse_equals("appeal_count:0", "appeals:0")
      assert_parse_equals("approval_count:0", "approvals:0")
      assert_parse_equals("replacement_count:0", "replacements:0")

      assert_parse_equals("order:comment_count", "order:comments")
      assert_parse_equals("order:note_count", "order:notes")
      assert_parse_equals("order:flag_count", "order:flags")
      assert_parse_equals("order:child_count", "order:children")
      assert_parse_equals("order:pool_count", "order:pools")
      assert_parse_equals("order:appeal_count", "order:appeals")
      assert_parse_equals("order:approval_count", "order:approvals")
      assert_parse_equals("order:replacement_count", "order:replacements")

      assert_parse_equals("order:comment_count", "order:Comment_count")
      assert_parse_equals("order:comment_count_asc", "order:COMMENTS_ASC")
      assert_parse_equals("order:custom", "order:Custom")
    end

    should "parse wildcard tags correctly" do
      assert_parse_equals("(wildcard *)", "*")
      assert_parse_equals("(wildcard *a)", "*a")
      assert_parse_equals("(wildcard a*)", "a*")
      assert_parse_equals("(wildcard *a*)", "*a*")
      assert_parse_equals("(wildcard a*b)", "a*b")

      assert_parse_equals("(and b (wildcard *))", "* b")
      assert_parse_equals("(and b (wildcard *a))", "*a b")
      assert_parse_equals("(and b (wildcard a*))", "a* b")
      assert_parse_equals("(and b (wildcard *a*))", "*a* b")

      assert_parse_equals("(and a (wildcard *))", "a *")
      assert_parse_equals("(and a (wildcard *b))", "a *b")
      assert_parse_equals("(and a (wildcard b*))", "a b*")
      assert_parse_equals("(and a (wildcard *b*))", "a *b*")

      assert_parse_equals("(and (not (wildcard *)) a)", "a -*")
      assert_parse_equals("(and (not (wildcard b*)) a)", "a -b*")
      assert_parse_equals("(and (not (wildcard *b)) a)", "a -*b")
      assert_parse_equals("(and (not (wildcard *b*)) a)", "a -*b*")

      assert_parse_equals("(or a (wildcard *))", "~a ~*")
      assert_parse_equals("(or a (wildcard *))", "~* ~a")
      assert_parse_equals("(or a (wildcard *a))", "~a ~*a")
      assert_parse_equals("(or a (wildcard *a))", "~*a ~a")

      assert_parse_equals("(or a (wildcard a*))", "a or a*")
      assert_parse_equals("(and a (wildcard a*))", "a and a*")

      assert_parse_equals("(and (wildcard a*) (wildcard b*))", "a* b*")
      assert_parse_equals("(or (wildcard a*) (wildcard b*))", "a* or b*")

      assert_parse_equals("(and a c (wildcard b*))", "a b* c")
      assert_parse_equals("(and (not (wildcard *)) a c)", "a -* c")
    end

    should "parse single tag queries correctly" do
      assert_parse_equals("a", "a")
      assert_parse_equals("a", "a ")
      assert_parse_equals("a", " a")
      assert_parse_equals("a", " a ")
      assert_parse_equals("a", "(a)")
      assert_parse_equals("a", "( a)")
      assert_parse_equals("a", "(a )")
      assert_parse_equals("a", " ( a ) ")
      assert_parse_equals("a", "((a))")
      assert_parse_equals("a", "( ( a ) )")
      assert_parse_equals("a", " ( ( a ) ) ")
    end

    should "parse spaces correctly" do
      assert_parse_equals("(and a b c d e)", "a\tb\nc\u0085d\u3000e")
      assert_parse_equals("(and (wildcard a*) (wildcard b*) (wildcard c*) (wildcard d*) (wildcard e*))", "a*\tb*\nc*\u0085d*\u3000e*")
      assert_parse_equals("(and a b c)", "a\tand\nb\u0085and\u3000c")
      assert_parse_equals("(or a b c)", "a\tor\nb\u0085or\u3000c")
      assert_parse_equals("(and source:a b)", "source:a\u3000b")

      ["skirt\u0009tail", "skirt\u000atail", "skirt\u000btail", "skirt\u000ctail", "skirt\u000dtail", "skirt\u0020tail",
       "skirt\u0085tail", "skirt\u00a0tail", "skirt\u1680tail", "skirt\u2000tail", "skirt\u2001tail", "skirt\u2002tail",
       "skirt\u2003tail", "skirt\u2004tail", "skirt\u2005tail", "skirt\u2006tail", "skirt\u2007tail", "skirt\u2008tail",
       "skirt\u2009tail", "skirt\u200atail", "skirt\u2028tail", "skirt\u2029tail", "skirt\u202ftail", "skirt\u205ftail",
       "skirt\u3000tail"].each do |search|
        assert_parse_equals("(and skirt tail)", search)
      end
    end

    should "parse nested AND queries correctly" do
      assert_parse_equals("(and a b)", "a b")
      assert_parse_equals("(and a b)", "(a b)")
      assert_parse_equals("(and a b)", "a (b)")
      assert_parse_equals("(and a b)", "(a) b")
      assert_parse_equals("(and a b)", "(a) (b)")
      assert_parse_equals("(and a b)", "((a) (b))")

      assert_parse_equals("(and a b c)", "a b c")
      assert_parse_equals("(and a b c)", "(a b) c")
      assert_parse_equals("(and a b c)", "((a) b) c")
      assert_parse_equals("(and a b c)", "(((a) b) c)")
      assert_parse_equals("(and a b c)", "((a b) c)")
      assert_parse_equals("(and a b c)", "((a) (b) (c))")

      assert_parse_equals("(and a b c)", "a (b c)")
      assert_parse_equals("(and a b c)", "a (b (c))")
      assert_parse_equals("(and a b c)", "(a (b (c)))")
      assert_parse_equals("(and a b c)", "(a (b c))")
      assert_parse_equals("(and a b c)", "(a b c)")

      assert_parse_equals("(and a b)", "a and b")
      assert_parse_equals("(and a b)", "a AND b")
      assert_parse_equals("(and a b)", "(a and b)")
      assert_parse_equals("(and a b c)", "a and b and c")
      assert_parse_equals("(and a b c)", "(a and b) and c")
      assert_parse_equals("(and a b c)", "a and (b and c)")
      assert_parse_equals("(and a b c)", "(a and b and c)")
    end

    should "parse nested OR queries correctly" do
      assert_parse_equals("(or a b)", "a or b")
      assert_parse_equals("(or a b)", "a OR b")
      assert_parse_equals("(or a b)", "(a or b)")
      assert_parse_equals("(or a b)", "(a) or (b)")

      assert_parse_equals("(or a b c)", "a or b or c")
      assert_parse_equals("(or a b c)", "(a or b) or c")
      assert_parse_equals("(or a b c)", "a or (b or c)")
      assert_parse_equals("(or a b c)", "(a or b or c)")

      assert_parse_equals("(or a b c d)", "a or (b or (c or d))")
      assert_parse_equals("(or a b c d)", "((a or b) or c) or d")
      assert_parse_equals("(or a b c d)", "(a or b) or (c or d)")
    end

    should "treat tags that start with 'and' or 'or' as tags" do
      assert_parse_equals("(or android orange_hair)", "android or orange_hair")
      assert_parse_equals("(and android orange_hair)", "android and orange_hair")
      assert_parse_equals("(and android orange_hair)", "orange_hair android")
    end

    should "parse the '~' operator correctly" do
      assert_parse_equals("(or a b)", "~a ~b")
      assert_parse_equals("(or a b c)", "~a ~b ~c")
      assert_parse_equals("(or a b c d)", "~a ~b ~c ~d")

      assert_parse_equals("a", "~a")
      assert_parse_equals("a", "(~a)")
      assert_parse_equals("a", "~(a)")
      assert_parse_equals("a", "~(~a)")
      assert_parse_equals("a", "~(~(~a))")

      assert_parse_equals("(not a)", "~(-a)")
      assert_parse_equals("(not a)", "-(~a)")
      assert_parse_equals("a", "-(~(-(~a)))")
      assert_parse_equals("a", "~(-(~(-a)))")

      assert_parse_equals("(and a b)", "a ~b")
      assert_parse_equals("(and a b)", "~a b")
      assert_parse_equals("(and a b)", "((a) ~b)")
      assert_parse_equals("(and a b)", "~(a b)")

      assert_parse_equals("(and a b)", "~a and ~b")
      assert_parse_equals("(or a b)", "~a or ~b")
      assert_parse_equals("(or (not a) (not b))", "~(-a) or ~(-b)")

      assert_parse_equals("(or a b)", "~(a) ~(b)")
      assert_parse_equals("(and a b)", "(~a) (~b)")

      assert_parse_equals("(and (or b c) a)", "(~a) ~b ~c")
      assert_parse_equals("(and (or b c) a)", "~a (~b ~c)")

      assert_parse_equals("(or a b c d)", "~a ~b or ~c ~d")
      assert_parse_equals("(and (or a b) (or c d))", "~a ~b and ~c ~d")
      assert_parse_equals("(and (or a b) (or c d))", "(~a ~b) (~c ~d)")
      assert_parse_equals("(or (and a b) (and c d))", "~(a b) ~(c d)")
      assert_parse_equals("(or (and a b) (and c d))", "(a b) or (c d)")

      assert_parse_equals("(and a b c d)",      " a  b  c  d")
      assert_parse_equals("(and a b c d)",      " a  b  c ~d")
      assert_parse_equals("(and a b c d)",      " a  b ~c  d")
      assert_parse_equals("(and (or c d) a b)", " a  b ~c ~d")
      assert_parse_equals("(and a b c d)",      " a ~b  c  d")
      assert_parse_equals("(and (or b d) a c)", " a ~b  c ~d")
      assert_parse_equals("(and (or b c) a d)", " a ~b ~c  d")
      assert_parse_equals("(and (or b c d) a)", " a ~b ~c ~d")
      assert_parse_equals("(and a b c d)",      "~a  b  c  d")
      assert_parse_equals("(and (or a d) b c)", "~a  b  c ~d")
      assert_parse_equals("(and (or a c) b d)", "~a  b ~c  d")
      assert_parse_equals("(and (or a c d) b)", "~a  b ~c ~d")
      assert_parse_equals("(and (or a b) c d)", "~a ~b  c  d")
      assert_parse_equals("(and (or a b d) c)", "~a ~b  c ~d")
      assert_parse_equals("(and (or a b c) d)", "~a ~b ~c  d")
      assert_parse_equals("(or a b c d)",       "~a ~b ~c ~d")
    end

    should "parse NOT queries correctly" do
      assert_parse_equals("(not a)", "-a")

      assert_parse_equals("(and (not b) a)", "(a -b)")
      assert_parse_equals("(and (not b) a)", "a (-b)")
      assert_parse_equals("(and (not b) a)", "((a) -b)")
    end

    should "eliminate double negations" do
      assert_parse_equals("(not a)", "-a")
      assert_parse_equals("(not a)", "-(-(-a))")

      assert_parse_equals("a", "-(-a)")
      assert_parse_equals("a", "-(-(-(-a)))")

      assert_parse_equals("(and a b c)", "a -(-(b)) c")
      assert_parse_equals("(and a b c d)", "a -(-(b -(-c))) d")

      assert_parse_equals("(and a b)", "-(-(a b))")
      assert_parse_equals("(or a b)", "-(-(a or b))")
      assert_parse_equals("(and (not b) a)", "-(-(a -b))")
      assert_parse_equals("(or (not a) (not b))", "-(-(-(a b)))")
      assert_parse_equals("(or (and a b) (and c d))", "-(-((a b) or (c d)))")
    end

    should "push negations down to the leaves" do
      assert_parse_equals("(or (not a) (not b))", "-(a b)")
      assert_parse_equals("(and (not a) (not b))", "-(a or b)")
      assert_parse_equals("(or (not rating:s) (not (wildcard a*)))", "-(a* rating:s)")
      assert_parse_equals("(and (not a) (not b))", "-(~a ~b)")
      assert_parse_equals("(and (or (not a) (not b)) (or (not c) (not d)))", "-((a b) or (c d))")
      assert_parse_equals("(or (and (not a) (not b)) (and (not c) (not d)))", "-((a or b) (c or d))")
    end

    should "apply DeMorgan's law" do
      assert_parse_equals("(or (not a) (not b))", "-(a b)")
      assert_parse_equals("(and (not a) (not b))", "-(a or b)")

      assert_parse_equals("(or (not a) (not b) (not c))", "-(a b c)")
      assert_parse_equals("(and (not a) (not b) (not c))", "-(a or b or c)")

      assert_parse_equals("(or a b c)", "-(-a -b -c)")
      assert_parse_equals("(and a b c)", "-(-a or -b or -c)")

      assert_parse_equals("(or (and (or (not c) (not d)) b) (not a))", "-(a -(b -(c d)))")
    end

    should "not apply the distributive law" do
      assert_parse_equals("(or (and b c) a)", "a or (b c)")
      assert_parse_equals("(or (and b c) a)", "(b c) or a")

      assert_parse_equals("(or (and a b) (and c d))", "(a b) or (c d)")

      assert_parse_equals("(or (and a b) (and c d) (and e f))", "(a b) or (c d) or (e f)")
    end

    should "not blow up on an OR of many ANDs" do
      query = (1..100).map { |i| "(a#{i} b#{i})" }.join(" or ")
      ast = PostQuery::Parser.parse(query, metatags: PostQueryBuilder::METATAGS).to_nnf

      assert_equal(:or, ast.type)
      assert_equal(100, ast.children.size)
      assert_equal(301, ast.nodes.count)
    end

    should "return the empty search for syntax errors" do
      assert_parse_equals("none", "(")
      assert_parse_equals("none", ")")
      assert_parse_equals("none", "-")
      assert_parse_equals("none", "~")

      assert_parse_equals("none", "(a")
      assert_parse_equals("none", ")a")
      assert_parse_equals("none", "-~a")
      assert_parse_equals("none", "~-a")
      assert_parse_equals("none", "~~a")
      assert_parse_equals("none", "--a")

      assert_parse_equals("none", "and")
      assert_parse_equals("none", "-and")
      assert_parse_equals("none", "~and")
      assert_parse_equals("none", "or")
      assert_parse_equals("none", "-or")
      assert_parse_equals("none", "~or")
      assert_parse_equals("none", "a and")
      assert_parse_equals("none", "a or")
      assert_parse_equals("none", "and a")
      assert_parse_equals("none", "or a")

      assert_parse_equals("none", "a -")
      assert_parse_equals("none", "a ~")

      assert_parse_equals("none", "(a b")
      assert_parse_equals("none", "(a (b)")

      assert_parse_equals("none", 'source:"foo')
      assert_parse_equals("none", 'source:"foo bar')
    end

    context "#to_infix" do
      should "format the query in infix notation" do
        assert_equal("", to_infix(""))
        assert_equal("", to_infix(" "))

        assert_equal("a", to_infix("a"))
        assert_equal("a b", to_infix("a b"))
        assert_equal("a b c", to_infix("a b c"))

        assert_equal("-a", to_infix("-a"))
        assert_equal("-(-a)", to_infix("-(-a)"))
        assert_equal("-(-(-a))", to_infix("-(-(-a))"))

        assert_equal("~a", to_infix("~a"))
        assert_equal("~a ~b", to_infix("~a ~b"))
        assert_equal("~a ~(b ~c)", to_infix("~a ~(b ~c)"))

        assert_equal("a b", to_infix("a and b"))
        assert_equal("a b c", to_infix("a and b and c"))
        assert_equal("a b c d", to_infix("a and b and c and d"))

        assert_equal("a or b", to_infix("a or b"))
        assert_equal("a or b or c", to_infix("a or b or c"))
        assert_equal("a or b or c or d", to_infix("a or b or c or d"))

        assert_equal("(a b) or (c d)", to_infix("a b or c d"))
        assert_equal("(~a ~b) (~c ~d)", to_infix("~a ~b and ~c ~d"))
        assert_equal("(a or b) (c or d)", to_infix("(a or b) and (c or d)"))

        assert_equal("a source:b", to_infix("a source:b"))
        assert_equal('a source:"b c"', to_infix('a source:"b c"'))
        assert_equal('a source:"\\""', to_infix('a source:"\\""'))
        assert_equal('a source:""', to_infix('a source:""'))

        # a trailing backslash or a backslash before a quote is escaped, so it doesn't escape the closing quote
        assert_equal('source:"a b\\\\"', to_infix('source:a\ b\\'))
        assert_equal('source:"a b\\\\"', to_infix('source:"a b\\\\"'))
        assert_equal('source:"a\\\\\\" b"', to_infix('source:a\"\ b'))
        assert_equal('source:"a\\\\\\" b"', to_infix('source:"a\\\\\\" b"'))
        assert_equal('source:"a \*"', to_infix('source:"a \*"'))
        assert_equal('source:"a \b"', to_infix('source:"a \b"'))

        assert_equal("a* b", to_infix("a* b"))

        assert_equal("none", to_infix("("))
      end
    end

    context "#is_simple_tag?" do
      should "return true for plain tags and false for search or post-edit metatags" do
        assert_equal(true, PostQuery.normalize("1girl").is_simple_tag?)
        assert_equal(true, PostQuery.normalize("re:zero").is_simple_tag?)
        assert_equal(false, PostQuery.normalize("rating:g").is_simple_tag?)
        assert_equal(false, PostQuery.normalize("pool:123").is_simple_tag?)
        assert_equal(false, PostQuery.normalize("newpool:foo").is_simple_tag?)
        assert_equal(false, PostQuery.normalize("newfavgroup:foo").is_simple_tag?)
        assert_equal(false, PostQuery.normalize("newfavgroup:").is_simple_tag?)
        assert_equal(false, PostQuery.normalize("char:chen").is_simple_tag?)
        assert_equal(false, PostQuery.normalize("copy:touhou").is_simple_tag?)
        assert_equal(false, PostQuery.normalize("-1girl").is_simple_tag?)
        assert_equal(false, PostQuery.normalize("1girl 1boy").is_simple_tag?)
      end
    end

    context "#is_list_of_ids?" do
      should "return true only for a single id: metatag with a comma-separated list of IDs" do
        assert_equal(true, PostQuery.normalize("id:1").is_list_of_ids?)
        assert_equal(true, PostQuery.normalize("id:1,2,3").is_list_of_ids?)
        assert_equal(false, PostQuery.normalize("id:>1").is_list_of_ids?)
        assert_equal(false, PostQuery.normalize("id:1..10").is_list_of_ids?)
        assert_equal(false, PostQuery.normalize("id:1,").is_list_of_ids?)
        assert_equal(false, PostQuery.normalize("-id:1,2").is_list_of_ids?)
        assert_equal(false, PostQuery.normalize("id:1,2 1girl").is_list_of_ids?)
        assert_equal(false, PostQuery.normalize("1girl").is_list_of_ids?)
      end
    end
  end
end
