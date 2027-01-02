require "test_helper"

class UploadMediaAssetsControllerTest < ActionDispatch::IntegrationTest
  context "The uploads media assets controller" do
    context "index action" do
      should "return 422 for true/false params that aren't true or false" do
        get_auth upload_media_assets_path, create(:user), params: { search: { is_posted: "abc" }}, as: :json
        assert_response 422
        assert_equal("is_posted must be true or false", response.parsed_body["message"])
      end

      should "show the user's uploads" do
        upload_media_asset = create(:upload_media_asset)
        get_auth upload_media_assets_path, upload_media_asset.upload.uploader

        assert_response :success
        assert_select ".media-asset-preview", count: 1
      end

      should "find uploads by whether they have a media asset" do
        user = create(:user)
        upload = create(:upload, uploader: user)
        active = create(:upload_media_asset, upload: upload, status: "active")
        failed = create(:upload_media_asset, upload: upload, media_asset: nil, status: "failed")

        get_auth upload_media_assets_path(search: { has_media_asset: true }), user, as: :json
        assert_equal([active.id], response.parsed_body.pluck("id"))

        get_auth upload_media_assets_path(search: { has_media_asset: false }), user, as: :json
        assert_equal([failed.id], response.parsed_body.pluck("id"))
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
          should respond_to_search(order: "id_asc").as_user { create(:moderator_user) }.with { [@upload_media_asset, @other_upload_media_asset] }

          should "search by whether the asset is posted" do
            create(:post, media_asset: @upload_media_asset.media_asset)

            get_auth upload_media_assets_path(search: { is_posted: true }), create(:moderator_user), as: :json
            assert_equal([@upload_media_asset.id], response.parsed_body.pluck("id"))

            get_auth upload_media_assets_path(search: { is_posted: false }), create(:moderator_user), as: :json
            assert_equal([@other_upload_media_asset.id], response.parsed_body.pluck("id"))
          end

          should "search by the tags of the asset's post" do
            create(:post, media_asset: @upload_media_asset.media_asset, tag_string: "touhou")
            create(:post, media_asset: @other_upload_media_asset.media_asset, tag_string: "original")

            get_auth upload_media_assets_path(search: { post_tags_match: "touhou" }), create(:moderator_user), as: :json
            assert_equal([@upload_media_asset.id], response.parsed_body.pluck("id"))
          end
        end

        context "as an anonymous user" do
          should respond_to_search.with { [] }
        end
      end

      context "for the assets in an upload" do
        setup do
          @upload = create(:upload, status: "completed", source: "https://www.pixiv.net/artworks/46324488", media_asset_count: 2)
          @asset1 = create(:upload_media_asset, upload: @upload)
          @asset2 = create(:upload_media_asset, upload: @upload)
          create(:upload_media_asset, upload: create(:upload, uploader: @upload.uploader))
        end

        should "only show the upload's assets, from first to last" do
          get_auth upload_upload_media_assets_path(@upload), @upload.uploader, as: :json

          assert_response :success
          assert_equal([@asset1.id, @asset2.id], response.parsed_body.pluck("id"))
        end

        should "render a gallery of the upload's assets" do
          get_auth upload_upload_media_assets_path(@upload), @upload.uploader

          assert_response :success
          assert_select ".media-asset-preview", count: 2
          assert_select ".active-tab", count: 1, text: "All"
        end

        should "return 400 for an upload_id param that is an array or hash" do
          get_auth "/upload_media_assets?upload_id[]", @upload.uploader
          assert_response 400

          get_auth upload_media_assets_path(upload_id: [@upload.id]), @upload.uploader
          assert_response 400

          get_auth upload_media_assets_path(upload_id: { a: @upload.id }), @upload.uploader
          assert_response 400
        end

        should "return 404 if the upload's ID isn't a whole number" do
          get_auth "/uploads/#{@upload.id},#{create(:upload).id}/assets.json", @upload.uploader
          assert_response 404

          get_auth "/uploads/#{@upload.id}abc/assets", @upload.uploader
          assert_response 404
        end

        should "not show the upload to other users" do
          get_auth upload_upload_media_assets_path(@upload), create(:user)

          assert_response :success
          assert_select ".media-asset-preview", count: 0
          assert_no_match(/46324488/, response.body)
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
        user = create(:user)
        @upload_media_asset = create(:upload_media_asset, status: "active", upload: create(:upload, uploader: user))
        get_auth upload_media_asset_path(@upload_media_asset), user

        assert_response :success
        assert_select "form[action='#{posts_path}'] input[name='upload_media_asset_id'][value='#{@upload_media_asset.id}']"
      end

      should "prefill the source with the page URL when the image URL can't be converted to a page URL" do
        user = create(:user)
        upload_media_asset = create(:upload_media_asset, status: "active", upload: create(:upload, uploader: user), source_url: "https://pbs.twimg.com/media/DCdZ_FhUIAAYKFN.jpg:orig", page_url: "https://twitter.com/noizave/status/875768175136317440")
        get_auth upload_media_asset_path(upload_media_asset), user

        assert_response :success
        assert_select "input[name='post[source]'][value='https://x.com/noizave/status/875768175136317440']"
      end

      should "redirect to the post if the file was already posted" do
        @upload_media_asset = create(:upload_media_asset)
        post = create(:post, md5: @upload_media_asset.media_asset.md5, media_asset: @upload_media_asset.media_asset)
        get_auth upload_media_asset_path(@upload_media_asset), @upload_media_asset.upload.uploader

        assert_redirected_to post
        assert_equal("Duplicate of post ##{post.id}", flash[:notice])
      end

      should "return the upload in the API even if the file was already posted" do
        @upload_media_asset = create(:upload_media_asset)
        create(:post, md5: @upload_media_asset.media_asset.md5, media_asset: @upload_media_asset.media_asset)
        get_auth upload_media_asset_path(@upload_media_asset), @upload_media_asset.upload.uploader, as: :json

        assert_response :success
        assert_equal(@upload_media_asset.id, response.parsed_body["id"])
      end

      should "show other users' uploads to moderators but not to members" do
        @upload_media_asset = create(:upload_media_asset)

        get_auth upload_media_asset_path(@upload_media_asset), create(:moderator_user)
        assert_response :success

        get_auth upload_media_asset_path(@upload_media_asset), create(:user)
        assert_response 403
      end

      should "return 406 for a .js request" do
        user = create(:user)
        upload = create(:completed_file_upload, uploader: user)
        get_auth upload_media_asset_path(upload.upload_media_assets.first, format: :js), user, xhr: true

        assert_response 406
      end

      should "not show someone else's uploads" do
        @upload_media_asset = create(:upload_media_asset)
        get upload_media_asset_path(@upload_media_asset)

        assert_response 403
      end
    end
  end
end
