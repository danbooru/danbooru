require "test_helper"

class PostQueryASTTest < ActiveSupport::TestCase
  def to_pretty_string(string)
    PostQuery.new(string).to_pretty_string
  end

  context "PostQuery::AST" do
    context "#to_pretty_string" do
      should "capitalize tags, but not metatags or wildcards" do
        assert_equal("Long Hair", to_pretty_string("long_hair"))
        assert_equal("rating:g", to_pretty_string("rating:g"))
        assert_equal('source:"a b"', to_pretty_string('source:"a b"'))
        assert_equal("long_*", to_pretty_string("long_*"))
      end

      should "join tags into a sentence" do
        assert_equal("A and B", to_pretty_string("a b"))
        assert_equal("A, B, and C", to_pretty_string("a b c"))
        assert_equal("A or B", to_pretty_string("a or b"))
        assert_equal("A, B, or C", to_pretty_string("a or b or c"))
      end

      should "put nested clauses in parentheses" do
        assert_equal("(A or B) and C", to_pretty_string("(a or b) c"))
        assert_equal("(A and B) or C", to_pretty_string("(a b) or c"))
      end

      should "show negated and optional tags" do
        assert_equal("-A and ~B", to_pretty_string("-a ~b"))
        assert_equal("-(A and B)", to_pretty_string("-(a b)"))
        assert_equal("~(A and B) and ~C", to_pretty_string("~(a b) ~c"))
      end

      should "be blank for empty searches and 'none' for invalid searches" do
        assert_equal("", to_pretty_string(""))
        assert_equal("none", to_pretty_string("("))
      end
    end

    context "#inspect" do
      should "show the structure of the search" do
        assert_equal("(and a (not b))", PostQuery.new("a -b").ast.inspect)
      end
    end

    context "#name, #value, and #quoted_value" do
      should "return nil for nodes that don't have them" do
        and_node = PostQuery.normalize("a b").ast
        tag_node = PostQuery.normalize("a").ast

        assert_nil(and_node.name)
        assert_equal("a", tag_node.name)
        assert_nil(tag_node.value)
        assert_nil(tag_node.quoted?)
        assert_nil(tag_node.quoted_value)
      end
    end
  end
end
