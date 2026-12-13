require "test_helper"

class UploadMediaAssetTest < ActiveSupport::TestCase
  context "during validation" do
    subject { build(:upload_media_asset) }

    should define_enum_for(:status).with_default(:pending)
    should allow_value("https://example.com/image.jpg").for(:source_url)
    should allow_value("file://image.jpg").for(:source_url)
    should_not allow_value("javascript:alert(1)").for(:source_url)
    should allow_value(nil).for(:page_url)
    should_not allow_value("file://image.jpg").for(:page_url)
  end
end
