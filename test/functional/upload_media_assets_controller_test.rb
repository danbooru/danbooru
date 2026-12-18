require "test_helper"

class UploadMediaAssetsControllerTest < ActionDispatch::IntegrationTest
  context "The uploads media assets controller" do
    context "index action" do
      should "work" do
        create(:upload)
        get upload_media_assets_path

        assert_response :success
      end

      context "with uploads by different users" do
        setup do
          @upload_media_asset = create(:upload_media_asset)
          @other_upload_media_asset = create(:upload_media_asset)
        end

        context "as an uploader" do
          should respond_to_search.as_user { @upload_media_asset.upload.uploader }.with { @upload_media_asset }
        end

        context "as a member who didn't upload anything" do
          should respond_to_search.as_user { create(:user) }.with { [] }
        end

        context "as a moderator" do
          should respond_to_search.as_user { create(:moderator_user) }.with { [@other_upload_media_asset, @upload_media_asset] }
        end

        context "as an anonymous user" do
          should respond_to_search.with { [] }
        end
      end

      should "ignore array and hash size params" do
        @upload_media_asset = create(:upload_media_asset)
        @user = @upload_media_asset.upload.uploader
        cookies[:post_preview_size] = "270"

        get_auth upload_media_assets_path(size: ["150"]), @user
        assert_response :success
        assert_select ".media-asset-gallery-270"

        get_auth upload_media_assets_path(size: { a: "150" }), @user
        assert_response :success
        assert_select ".media-asset-gallery-270"

        get_auth upload_media_assets_path(size: ["150"], format: :js), @user, xhr: true
        assert_response :success
        assert_match(/media-asset-preview-270/, response.body)
      end
    end

    context "show action" do
      should "show the uploader their own upload" do
        @upload_media_asset = create(:upload_media_asset)
        get_auth upload_media_asset_path(@upload_media_asset), @upload_media_asset.upload.uploader

        assert_response :success
      end

      should "not show someone else's uploads" do
        @upload_media_asset = create(:upload_media_asset)
        get upload_media_asset_path(@upload_media_asset)

        assert_response 403
      end
    end
  end
end
