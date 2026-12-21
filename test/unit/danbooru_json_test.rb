require "test_helper"

class DanbooruJSONTest < ActiveSupport::TestCase
  context "Danbooru::JSON" do
    context ".parse" do
      should "parse valid JSON" do
        assert_equal("東方", Danbooru::JSON.parse('{"name": "東方"}')[:name])
        assert_equal([1, 2], Danbooru::JSON.parse("[1, 2]"))
      end

      should "return nil for nil, blank, or malformed input" do
        assert_nil(Danbooru::JSON.parse(nil))
        assert_nil(Danbooru::JSON.parse(""))
        assert_nil(Danbooru::JSON.parse(" "))
        assert_nil(Danbooru::JSON.parse("{"))
      end

      should "return nil for text that isn't valid in its encoding" do
        assert_nil(Danbooru::JSON.parse("{\"name\": \"\xFF\"}"))
        assert_nil(Danbooru::JSON.parse("{\"name\": \"\x81\"}".dup.force_encoding("Shift_JIS")))
      end

      should "return nil for text that can't be converted to UTF-8" do
        assert_nil(Danbooru::JSON.parse("{\"name\": \"\x81\xAD\"}".dup.force_encoding("Shift_JIS")))
      end
    end
  end
end
