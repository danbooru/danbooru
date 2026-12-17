# frozen_string_literal: true

require "test_helper"

class PostQueryTest < ActiveSupport::TestCase
  context "PostQuery#error" do
    should "return nil for a valid search" do
      assert_nil(PostQuery.new("").error)
      assert_nil(PostQuery.new("touhou").error)
      assert_nil(PostQuery.new("~touhou ~blah* -score:>5 date:2026-11-21 order:score").error)
    end

    should "return what's wrong with an invalid search" do
      assert_equal("'foo' is not a valid integer", PostQuery.new("score:foo").error)
      assert_equal("'foo' is not a valid integer", PostQuery.new("touhou or -score:foo").error)
      assert_equal("'2026-13-01' is not a valid date", PostQuery.new("date:2026-13-01").error)
      assert_equal("order:id and order:score can't be used together.", PostQuery.new("order:id order:score").error)
      assert_equal("'random:foo' must be a number", PostQuery.new("random:foo").error)
    end
  end
end
