require "test_helper"

class MediaMetadataTest < ActiveSupport::TestCase
  context "A new media metadata" do
    should "have empty metadata by default" do
      assert_equal({}, MediaMetadata.new.metadata.metadata)
    end
  end
end
