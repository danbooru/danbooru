require "test_helper"

class DanbooruURLTest < ActiveSupport::TestCase
  context "Danbooru::URL" do
    should "percent-encode Unicode spaces in the path as UTF-8" do
      assert_equal("/a%E3%80%80b%C2%A0c", Danbooru::URL.parse("https://example.com/a\u3000b\u00A0c").path)
      assert_equal("/a%E3%80%80b%C2%A0c", Danbooru::URL.parse("https://example.com/a%E3%80%80b%C2%A0c").path)
    end
  end
end
