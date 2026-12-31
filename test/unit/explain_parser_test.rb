require "test_helper"

class ExplainParserTest < ActiveSupport::TestCase
  context "ExplainParser" do
    should "estimate 0 rows for an empty relation" do
      create(:post)

      assert_equal(0, ExplainParser.new(Post.none).row_count)
      assert_operator(ExplainParser.new(Post.all).row_count, :>, 0)
    end
  end
end
