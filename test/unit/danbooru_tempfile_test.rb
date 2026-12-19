require "test_helper"

class DanbooruTempfileTest < ActiveSupport::TestCase
  context "Danbooru::Tempfile" do
    should "delete the tempfile when it's closed" do
      tempfile = Danbooru::Tempfile.new("test")
      path = tempfile.path
      assert(File.exist?(path))

      tempfile.close

      assert_not(File.exist?(path))
    end
  end
end
