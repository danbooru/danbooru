require "test_helper"

class IqdbClientTest < ActiveSupport::TestCase
  context "IqdbClient" do
    context "#add_post" do
      should "close the thumbnail file after adding the post" do
        mock_iqdb_enable!
        post = create(:post_with_file, filename: "jpg/test.jpg")
        file = nil

        IqdbClient.any_instance.expects(:add).with do |post_id, media_file|
          file = media_file.file
          post_id == post.id && !file.closed?
        end

        IqdbClient.new.add_post(post)

        assert_equal(true, file.closed?)
      end
    end
  end
end
