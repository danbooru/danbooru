require "test_helper"

class MediaMetadataControllerTest < ActionDispatch::IntegrationTest
  context "The media metadata controller" do
    context "index action" do
      should "list the metadata" do
        create(:media_metadata)
        get media_metadata_path, as: :json

        assert_response :success
        assert_equal(MediaMetadata.last.id, response.parsed_body.first["id"])
        assert_equal(MediaMetadata.last.media_asset_id, response.parsed_body.first["media_asset_id"])
      end

      should "work with the only=media_asset param" do
        metadata = create(:media_metadata)
        get media_metadata_path(only: "media_asset"), as: :json

        assert_response :success
        assert_equal(metadata.media_asset.id, response.parsed_body.sole.dig("media_asset", "id"))
      end

      context "searching" do
        setup do
          @jpg = create(:media_metadata, metadata: { "File:FileType" => "JPEG", "File:ColorComponents" => 3, "ExifIFD:ExifVersion" => "0210" }, commit_hash: "aaaa", committed_at: Time.utc(2026, 1, 1))
          @gif = create(:media_metadata, metadata: { "File:FileType" => "GIF", "GIF:GIFVersion" => "89a" }, commit_hash: "bbbb", committed_at: Time.utc(2026, 2, 1))
          @png = create(:media_metadata, metadata: { "File:FileType" => "PNG", "PNG:ColorType" => "RGB", "PNG:Gamma" => 2.2, "PNG:Comment" => "[1]" })
        end

        should respond_to_search(has_metadata: true).with { [@png, @gif, @jpg] }
        should respond_to_search(commit_hash: "aaaa").with { [@jpg] }
        should respond_to_search(committed_at: "2026-02-01T00:00:00Z").with { [@gif] }

        should respond_to_search(metadata_has_key: "File:ColorComponents").with { [@jpg] }
        should respond_to_search(metadata: { "File:ColorComponents": 3 }).with { [@jpg] }
        should respond_to_search(metadata: { "File:ColorComponents": "3" }).with { [@jpg] }
        should respond_to_search(metadata: { "ExifIFD:ExifVersion": "0210", "File:ColorComponents": "3" }).with { [@jpg] }

        should respond_to_search(metadata_has_key: "GIF:GIFVersion").with { [@gif] }
        should respond_to_search(metadata: { "GIF:GIFVersion": "89a" }).with { [@gif] }

        should respond_to_search(metadata_has_key: "PNG:ColorType").with { [@png] }
        should respond_to_search(metadata: { "PNG:ColorType": "RGB" }).with { [@png] }
        should respond_to_search(metadata: { "PNG:Gamma": "2.2" }).with { [@png] }
        should respond_to_search(metadata: { "PNG:Gamma": "2" }).with { [] }
        should respond_to_search(metadata: { "PNG:Comment": "[1]" }).with { [@png] }
      end
    end
  end
end
