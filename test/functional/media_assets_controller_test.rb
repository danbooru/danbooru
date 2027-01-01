require "test_helper"

class MediaAssetsControllerTest < ActionDispatch::IntegrationTest
  context "The media assets controller" do
    context "index action" do
      setup do
        @media_asset = create(:media_asset)
      end

      should "return 422 for true/false params that aren't true or false" do
        get media_assets_path, params: { search: { is_posted: "abc" }}, as: :json
        assert_response 422
        assert_equal("is_posted must be true or false", response.parsed_body["message"])
      end

      should "list the media assets" do
        get media_assets_path, as: :json

        assert_response :success
        assert_equal([@media_asset.id], response.parsed_body.pluck("id"))
      end

      should "return 422 for a min_score param that isn't an integer" do
        get media_assets_path, params: { search: { ai_tags_match: "solo", min_score: ["1", "2"] }}, as: :json
        assert_response 422
        assert_equal("min_score must be an integer", response.parsed_body["message"])

        get media_assets_path, params: { search: { ai_tags_match: "solo", min_score: { a: "1" }}}, as: :json
        assert_response 422
      end

      should "not invert the other filters for a negated tag in ai_tags_match" do
        create(:media_asset)

        get media_assets_path, params: { search: { id: @media_asset.id, ai_tags_match: "-foo" }}, as: :json

        assert_response :success
        assert_equal([@media_asset.id], response.parsed_body.pluck("id"))
      end

      context "searching for a media asset the user can't see" do
        setup do
          @post = create(:post, is_banned: true)
          @hidden_asset = @post.media_asset
          @user = create(:user)
        end

        should "return an error for partial searches by non-moderators" do
          get_auth media_assets_path(search: { md5_like: "0*" }), @user, as: :json
          assert_response 422
          assert_equal("md5 only allows exact matches (md5_like isn't allowed)", response.parsed_body["message"])

          get_auth media_assets_path(search: { md5_gt: "0" }), @user, as: :json
          assert_response 422

          get_auth media_assets_path(search: { pixel_hash_not_regex: "^0" }), @user, as: :json
          assert_response 422

          get_auth media_assets_path(search: { file_key_ilike: "0*" }), @user, as: :json
          assert_response 422

          get_auth media_assets_path(search: { md5_regex: "^0" }), @user
          assert_response 422
        end

        should "return an error for partial searches in nested searches by non-moderators" do
          get_auth uploads_path(search: { media_assets: { md5_regex: "^0" }}), @user, as: :json
          assert_response 422
        end

        should "allow other exact forms by non-moderators" do
          get_auth media_assets_path(search: { md5_array: [@hidden_asset.md5] }), @user, as: :json
          assert_equal([@hidden_asset.id], response.parsed_body.pluck("id"))

          get_auth media_assets_path(search: { md5_comma: @hidden_asset.md5 }), @user, as: :json
          assert_equal([@hidden_asset.id], response.parsed_body.pluck("id"))

          get_auth media_assets_path(search: { md5_eq: @hidden_asset.md5 }), @user, as: :json
          assert_equal([@hidden_asset.id], response.parsed_body.pluck("id"))
        end

        should "allow exact searches by non-moderators" do
          get_auth media_assets_path(search: { md5: @hidden_asset.md5 }), @user, as: :json

          assert_equal([@hidden_asset.id], response.parsed_body.pluck("id"))
        end

        should "allow partial searches by moderators" do
          get_auth media_assets_path(search: { md5_like: "#{@hidden_asset.md5.first(4)}*" }), create(:moderator_user), as: :json

          assert_equal([@hidden_asset.id], response.parsed_body.pluck("id"))
        end

        should "not allow range searches in ai_tags_match by non-moderators" do
          %w[md5 pixelhash].each do |metatag|
            get_auth media_assets_path(search: { id: @hidden_asset.id, ai_tags_match: "#{metatag}:>=#{"0" * 32}" }), @user, as: :json

            assert_equal([], response.parsed_body.pluck("id"), metatag)
          end
        end

        should "use the policy's searchable attributes for hash metatags in ai_tags_match" do
          MediaAssetPolicy.any_instance.stubs(:searchable_attributes).returns(%i[id md5 pixel_hash])

          %w[md5 pixelhash].each do |metatag|
            get_auth media_assets_path(search: { id: @hidden_asset.id, ai_tags_match: "#{metatag}:>=#{"0" * 32}" }), @user, as: :json

            assert_equal([@hidden_asset.id], response.parsed_body.pluck("id"), metatag)
          end
        end

        should "allow range searches in ai_tags_match by moderators" do
          get_auth media_assets_path(search: { id: @hidden_asset.id, ai_tags_match: "md5:>=#{"0" * 32}" }), create(:moderator_user), as: :json

          assert_equal([@hidden_asset.id], response.parsed_body.pluck("id"))
        end
      end

      context "the limit param" do
        setup do
          create_list(:media_asset, 2)
          @user = create(:user, per_page: 2)
        end

        should "use the user's per page setting by default" do
          get_auth media_assets_path, @user, as: :json
          assert_equal(2, response.parsed_body.size)
        end

        should "use the limit param" do
          get_auth media_assets_path(limit: 1), @user, as: :json
          assert_equal(1, response.parsed_body.size)
        end

        should "use the user's per page setting for a blank limit param" do
          get_auth media_assets_path(limit: ""), @user, as: :json
          assert_equal(2, response.parsed_body.size)
        end
      end

      should "use the default size" do
        get media_assets_path

        assert_response :success
        assert_select ".media-asset-preview-180"
      end

      should "use the size URL param" do
        get media_assets_path(size: 225)

        assert_response :success
        assert_select ".media-asset-preview-225"
      end

      should "use the size cookie" do
        cookies[:post_preview_size] = "225"
        get media_assets_path

        assert_response :success
        assert_select ".media-asset-preview-225"
      end

      should "use the default size for unsupported sizes" do
        get media_assets_path(size: 999)
        assert_response :success
        assert_select ".media-asset-gallery-180"
        assert_select ".media-asset-preview-180"

        cookies[:post_preview_size] = "abc"
        get media_assets_path
        assert_response :success
        assert_select ".media-asset-gallery-180"
        assert_select ".media-asset-preview-180"
      end

      should respond_to_search.with { @media_asset }
      should respond_to_search(metadata: { "File:ColorComponents" => 3 }).with { @media_asset }
      should respond_to_search(metadata: { "File:ColorComponents" => 4 }).with { [] }

      context "searching by whether the asset is posted" do
        setup do
          @posted_asset = create(:post, media_asset: build(:media_asset)).media_asset
        end

        should respond_to_search(is_posted: "true").with { @posted_asset }
        should respond_to_search(is_posted: "false").with { @media_asset }
      end

      should "show the metadata being searched for in the search form" do
        get media_assets_path(search: { metadata: { "File:ColorComponents" => 3 }})

        assert_response :success
        assert_select "form input[name='search[metadata][File:ColorComponents]'][value='3']"
      end

      should "highlight the tab for the current is_posted filter" do
        get media_assets_path
        assert_select ".active-tab", count: 1, text: "All"

        get media_assets_path(search: { is_posted: true })
        assert_select ".active-tab", count: 1, text: "Posted"

        get media_assets_path(search: { is_posted: false })
        assert_select ".active-tab", count: 1, text: "Unposted"
      end

      should "show the assets in a table with mode=table" do
        get media_assets_path(mode: "table")

        assert_response :success
        assert_select "#media-asset-#{@media_asset.id}" do
          assert_select ".image-width-column", text: "1000"
          assert_select ".file-ext-column", text: "jpg"
          assert_select ".metadata-column a[href=?]", media_asset_path(@media_asset)
        end
      end

      should "follow the show page's prev/next pagination links" do
        @asset1, @asset2, @asset3, @asset4, @asset5 = create_list(:media_asset, 5).sort_by(&:id)

        # left arrow (data-shortcut="a"): jumps to the next higher id.
        get media_assets_path(search: { id: ">#{@asset3.id}", order: "id_asc" }, limit: 1, redirect: true)
        assert_redirected_to media_asset_path(@asset4)

        follow_redirect!
        assert_response :success

        # right arrow (data-shortcut="d"): jumps to the next lower id.
        get media_assets_path(search: { id: "<#{@asset3.id}", order: "id_desc" }, limit: 1, redirect: true)
        assert_redirected_to media_asset_path(@asset2)

        follow_redirect!
        assert_response :success
      end

      should "show failed media assets without metadata in the gallery view" do
        failed_asset = create(:media_asset, status: :failed, media_metadata: nil)

        get media_assets_path

        assert_response :success
        assert_select ".media-asset-preview", count: 2
      end
    end

    context "searching media assets" do
      should "match nothing for decimal numbers too large for a float" do
        create(:media_asset, duration: nil)
        asset = create(:media_asset, duration: 10.4)

        get media_assets_path(search: { duration: "1e400" }), as: :json
        assert_response :success
        assert_equal([], response.parsed_body)

        get media_assets_path(search: { duration: "-1e400" }), as: :json
        assert_response :success
        assert_equal([], response.parsed_body)

        get media_assets_path(search: { duration: "<1e400" }), as: :json
        assert_response :success
        assert_equal([asset.id], response.parsed_body.pluck("id"))
      end

      should "ignore case when searching by pixel hash" do
        asset = create(:media_asset, pixel_hash: "abcdef0123456789abcdef0123456789")
        create(:media_asset)

        get media_assets_path(search: { pixel_hash: "ABCDEF0123456789ABCDEF0123456789" }), as: :json
        assert_response :success
        assert_equal([asset.id], response.parsed_body.pluck("id"))
      end

      should "only find records without a value with _not=any" do
        image = create(:media_asset, duration: nil)
        create(:media_asset, duration: 10)

        get media_assets_path(format: :json, search: { duration_not: "any" })
        assert_response :success
        assert_equal([image.id], response.parsed_body.pluck("id"))
      end

      should "find no media assets for an AI tag that doesn't exist, and every asset when it's negated" do
        ai_tag = create(:ai_tag, tag: create(:tag, name: "solo"), score: 90)

        get media_assets_path(search: { ai_tags_match: "solo" }), as: :json
        assert_equal([ai_tag.media_asset_id], response.parsed_body.pluck("id"))

        get media_assets_path(search: { ai_tags_match: "does_not_exist" }), as: :json
        assert_equal([], response.parsed_body)

        get media_assets_path(search: { ai_tags_match: "-does_not_exist" }), as: :json
        assert_equal([ai_tag.media_asset_id], response.parsed_body.pluck("id"))
      end

      should "find no media assets for ai_tags_match with only a comma" do
        asset = create(:media_asset)
        create(:ai_tag, media_asset: asset, tag: create(:tag, name: "solo"), score: 90)

        get media_assets_path(search: { ai_tags_match: "solo" }), as: :json
        assert_equal([asset.id], response.parsed_body.pluck("id"))

        get media_assets_path(search: { ai_tags_match: "," }), as: :json
        assert_response :success
        assert_equal([], response.parsed_body)
      end

      should "return no media assets for numbers too large for the column" do
        user = create(:user)
        asset = create(:media_asset, image_width: 800, image_height: 600, file_size: 1234)

        get_auth media_assets_path(format: :json, search: { ai_tags_match: "width:>3000000000" }), user
        assert_response :success
        assert_equal([], response.parsed_body)

        get_auth media_assets_path(format: :json, search: { ai_tags_match: "filesize:<2048m" }), user
        assert_response :success
        assert_equal([asset.id], response.parsed_body.pluck("id"))
      end

      should "return 422 for a metadata param that isn't a hash" do
        create(:media_asset)

        get media_assets_path(format: :json, search: { metadata: "foo" })
        assert_response 422
        assert_equal("metadata has an invalid value", response.parsed_body["message"])

        get media_assets_path(format: :json, search: { metadata: ["foo"] })
        assert_response 422
        assert_equal("metadata has an invalid value", response.parsed_body["message"])
      end
    end

    context "show action" do
      setup do
        @user1 = create(:user)
        @user2 = create(:user)
        @upload1 = create(:completed_source_upload, uploader: @user1)
        @upload2 = create(:completed_source_upload, uploader: @user2, upload_media_assets: [build(:upload_media_asset, media_asset: @upload1.media_assets.first)])
      end

      should "show the AI tags" do
        @media_asset = create(:media_asset)
        @ai_tags = create_list(:ai_tag, 10, media_asset: @media_asset)

        get media_asset_path(@media_asset)

        assert_response :success
        assert_select "a", text: @ai_tags.first.tag.pretty_name
      end

      should "link AI tags to their wiki or artist page" do
        @media_asset = create(:media_asset)
        create(:ai_tag, media_asset: @media_asset, tag: create(:general_tag, name: "solo"))
        create(:ai_tag, media_asset: @media_asset, tag: create(:general_tag, name: "2019"))
        create(:ai_tag, media_asset: @media_asset, tag: create(:artist_tag, name: "bkub"))
        get media_asset_path(@media_asset)

        assert_response :success
        assert_select "li[data-tag-name='solo'] a[href=?]", wiki_page_path("solo"), text: "?"
        assert_select "li[data-tag-name='2019'] a[href=?]", wiki_page_path("~2019"), text: "?"
        assert_select "li[data-tag-name='bkub'] a[href=?]", show_or_new_artists_path(name: "bkub"), text: "?"
      end

      should "show the asset's sources" do
        @media_asset = create(:media_asset)
        create(:upload_media_asset, media_asset: @media_asset, source_url: "https://i.pximg.net/img-original/img/2014/10/03/18/10/20/46324488_p0.png")
        get media_asset_path(@media_asset)

        assert_response :success
        assert_select "tr", text: %r{Source\s+https://www\.pixiv\.net/artworks/46324488}
        assert_select ".media-asset-component a[title='https://www.pixiv.net/artworks/46324488']"
      end

      should "not show the sources of an asset whose post the user can't see" do
        @media_asset = create(:media_asset)
        create(:upload_media_asset, media_asset: @media_asset, source_url: "https://i.pximg.net/img-original/img/2014/10/03/18/10/20/46324488_p0.png")
        create(:post, md5: @media_asset.md5, media_asset: @media_asset, is_banned: true)
        get media_asset_path(@media_asset)

        assert_response :success
        assert_no_match(/46324488/, response.body)
      end

      should "show the duration of videos" do
        get media_asset_path(create(:media_asset, file_ext: "mp4", duration: 65.5))
        assert_response :success
        assert_select "tr", text: /Duration\s+1:05\.5/

        get media_asset_path(create(:media_asset))
        assert_response :success
        assert_select "tr", text: /Duration/, count: 0
      end

      should "render the media asset page when its post's source isn't a valid URL" do
        post = create(:post_with_file, source: "https://-a.com/")
        get media_asset_path(post.media_asset)

        assert_response :success
      end

      should "return 406 for a .js request" do
        get media_asset_path(create(:media_asset), format: :js)

        assert_response 406
      end

      should "show the delete file link at the end of the menu for admins" do
        @media_asset = create(:media_asset)

        get_auth media_asset_path(@media_asset), create(:admin_user)

        assert_select ".popup-menu-content li:last-child a[data-method=delete][href=?]", media_asset_path(@media_asset), text: /Delete file/
      end

      should "only show the delete link to admins, and only when the asset doesn't have a post" do
        asset = create(:media_asset)

        get_auth media_asset_path(asset), create(:admin_user)
        assert_select "a[data-method='delete'][href='#{media_asset_path(asset)}']", count: 1

        get_auth media_asset_path(asset), create(:user)
        assert_response :success
        assert_select "a[data-method='delete'][href='#{media_asset_path(asset)}']", count: 0

        post = create(:post)
        get_auth media_asset_path(post.media_asset), create(:admin_user)
        assert_response :success
        assert_select "a[data-method='delete'][href='#{media_asset_path(post.media_asset)}']", count: 0
      end

      should "not show the md5 or pixel_hash for assets belonging to posts not visible to the current user" do
        @media_asset = create(:media_asset)
        @post = create(:post, md5: @media_asset.md5, is_banned: true)

        get media_asset_path(@media_asset), as: :json
        assert_response :success
        assert_nil(response.parsed_body[:md5])
        assert_nil(response.parsed_body[:pixel_hash])
        assert_nil(response.parsed_body[:file_key])
        assert_nil(response.parsed_body[:variants])

        get media_asset_path(@media_asset)
        assert_response :success
        assert_no_match(@media_asset.md5, response.body)
        assert_no_match(@media_asset.pixel_hash, response.body)
      end

      should "show the md5 and pixel_hash for assets belonging to posts visible to the current user" do
        @media_asset = create(:media_asset)
        @post = create(:post, md5: @media_asset.md5, is_banned: true)

        get_auth media_asset_path(@media_asset), create(:approver), as: :json
        assert_response :success
        assert_equal(@media_asset.md5, response.parsed_body[:md5])
        assert_equal(@media_asset.pixel_hash, response.parsed_body[:pixel_hash])

        get_auth media_asset_path(@media_asset), create(:approver)
        assert_response :success
        assert_match(@media_asset.md5, response.body)
        assert_match(@media_asset.pixel_hash, response.body)
      end

      should "not show the image for the old asset of a replacement on a post not visible to the current user" do
        @replacement = create(:post_replacement)
        @replacement.post.update!(is_banned: true)
        @old_asset = @replacement.old_media_asset
        assert_nil(@old_asset.post)

        get media_asset_path(@old_asset), as: :json

        assert_response :success
        assert_nil(response.parsed_body[:md5])
        assert_nil(response.parsed_body[:pixel_hash])
        assert_nil(response.parsed_body[:file_key])
        assert_nil(response.parsed_body[:variants])

        get media_asset_path(@old_asset)
        assert_response :success
        assert_no_match(@old_asset.md5, response.body)
        assert_no_match(@old_asset.pixel_hash, response.body)
        assert_no_match(@old_asset.file_key, response.body)

        get media_assets_path(search: { id: @old_asset.id }), as: :json
        assert_response :success
        assert_equal([@old_asset.id], response.parsed_body.pluck("id"))
        assert_nil(response.parsed_body.first["md5"])
        assert_nil(response.parsed_body.first["pixel_hash"])

        get media_assets_path(search: { id: @old_asset.id })
        assert_response :success
        assert_no_match(@old_asset.file_key, response.body)
      end

      should "show the image for the old asset of a replacement to users who can see the post" do
        @replacement = create(:post_replacement)
        @replacement.post.update!(is_banned: true)
        @old_asset = @replacement.old_media_asset

        get_auth media_asset_path(@old_asset), create(:approver), as: :json

        assert_response :success
        assert_equal(@old_asset.md5, response.parsed_body[:md5])
      end

      should "show the image for the old asset of a replacement on a visible post" do
        @replacement = create(:post_replacement)
        @old_asset = @replacement.old_media_asset

        get media_asset_path(@old_asset), as: :json

        assert_response :success
        assert_equal(@old_asset.md5, response.parsed_body[:md5])
      end

      should "not show the md5, pixel_hash, file_key, or variants for assets that are still processing" do
        @media_asset = create(:media_asset, status: "processing")

        get_auth media_asset_path(@media_asset), create(:admin_user), as: :json

        assert_response :success
        assert_equal("processing", response.parsed_body["status"])
        assert_nil(response.parsed_body["md5"])
        assert_nil(response.parsed_body["pixel_hash"])
        assert_nil(response.parsed_body["file_key"])
        assert_nil(response.parsed_body["variants"])
      end

      should "embed Flash files in a sandboxed iframe" do
        @media_asset = create(:media_asset, file_ext: "swf")
        get media_asset_path(@media_asset)

        assert_response :success
        assert_select "iframe.flash-player[sandbox=allow-scripts][srcdoc*=?]", @media_asset.variant(:original).file_url
      end

      should "work for a deleted asset" do
        @media_asset = create(:media_asset, status: "deleted", media_metadata: nil)
        get media_asset_path(@media_asset)

        assert_response :success
        assert_select "p", text: "Image deleted."
      end

      should "work for an asset that is still processing and has no metadata yet" do
        media_asset = create(:media_asset, status: "processing", media_metadata: nil)
        get_auth media_asset_path(media_asset), create(:admin_user)

        assert_response :success
        assert_select ".media-asset-component svg.spinner-icon", count: 1
        assert_select "th", text: "File Type"
      end

      should "work for a failed asset without metadata" do
        media_asset = create(:media_asset, status: :failed, media_metadata: nil)
        get media_asset_path(media_asset)

        assert_response :success
        assert_select "th", text: "File Type"
      end

      should "not show the md5 or pixel_hash of a deleted asset" do
        @media_asset = create(:media_asset, status: "deleted")

        get_auth media_asset_path(@media_asset), create(:admin_user), as: :json

        assert_response :success
        assert_equal(@media_asset.id, response.parsed_body[:id])
        assert_nil(response.parsed_body[:md5])
        assert_nil(response.parsed_body[:pixel_hash])
      end

      should "show a user their own upload ID" do
        get_auth media_asset_path(@upload1.media_assets.first), @user1
        assert_select "a[href='/uploads/#{@upload1.id}']", count: 1, text: "##{@upload1.id}"

        get_auth media_asset_path(@upload2.media_assets.first), @user2
        assert_select "a[href='/uploads/#{@upload2.id}']", count: 1, text: "##{@upload2.id}"
      end

      should "not show a user's upload ID to another user" do
        get_auth media_asset_path(@upload2.media_assets.first), @user1
        assert_select "a[href='/uploads/#{@upload2.id}']", count: 0

        get_auth media_asset_path(@upload1.media_assets.first), @user2
        assert_select "a[href='/uploads/#{@upload1.id}']", count: 0
      end

      should "show all upload IDs to a mod" do
        get_auth media_asset_path(@upload1.media_assets.first), create(:moderator_user)
        assert_select "a[href='/uploads/#{@upload1.id}']", count: 1, text: "##{@upload1.id}"
        assert_select "a[href='/uploads/#{@upload2.id}']", count: 1, text: "##{@upload2.id}"
      end
    end

    context "image action" do
      setup do
        @media_asset = create(:media_asset)
      end

      should "redirect to the file for the variant" do
        get media_asset_image_path(@media_asset, "180x180")
        assert_redirected_to @media_asset.variant("180x180").file_url

        get media_asset_image_path(@media_asset, "original")
        assert_redirected_to @media_asset.variant("original").file_url
      end

      should "return 404 for a variant that doesn't exist" do
        get media_asset_image_path(@media_asset, "foo")
        assert_response 404
      end

      should "not show the file for a post the user can't see" do
        create(:post, md5: @media_asset.md5, media_asset: @media_asset, is_banned: true)

        get media_asset_image_path(@media_asset, "original")
        assert_response 403

        get_auth media_asset_image_path(@media_asset, "original"), create(:approver)
        assert_redirected_to @media_asset.variant("original").file_url
      end

      should "return 404 for an asset that is still processing" do
        @media_asset.update!(status: "processing")
        get media_asset_image_path(@media_asset, "original")

        assert_response 404
      end

      should "not show the file of a deleted asset" do
        @media_asset.update!(status: "deleted")
        get_auth media_asset_image_path(@media_asset, "original"), create(:admin_user)

        assert_response 403
      end
    end

    context "destroy action" do
      should "delete the asset's files" do
        @admin = create(:admin_user)
        @media_asset = MediaAsset.upload!("test/files/jpg/test.jpg")
        delete_auth media_asset_path(@media_asset), @admin

        assert_redirected_to @media_asset

        assert_equal("deleted", @media_asset.reload.status)
        @media_asset.variants.each do |variant|
          assert_nil(variant.open_file)
        end

        assert_equal(1, ModAction.count)
        assert_equal("media_asset_delete", ModAction.last.category)
        assert_equal(@media_asset, ModAction.last.subject)
        assert_equal(@admin, ModAction.last.creator)
      end

      should "keep the files of a newer upload of the same image when a failed upload's file is deleted" do
        failed_asset = MediaAsset.upload!("test/files/jpg/test.jpg")
        failed_asset.update!(status: :failed)
        asset = MediaAsset.upload!("test/files/jpg/test.jpg")
        delete_auth media_asset_path(failed_asset), create(:admin_user)

        assert_redirected_to failed_asset
        assert_equal("deleted", failed_asset.reload.status)
        assert_equal([true] * asset.variants.size, asset.variants.map { |variant| File.exist?("#{@temp_dir}#{variant.file_path}") })
      end

      should "work for an asset that was already deleted" do
        admin = create(:admin_user)
        media_asset = MediaAsset.upload!("test/files/jpg/test.jpg")
        media_asset.trash!(admin)

        delete_auth media_asset_path(media_asset), admin
        assert_redirected_to media_asset
        assert_equal("deleted", media_asset.reload.status)
      end

      should "keep the files of a new upload of the same image when the old upload is deleted again" do
        admin = create(:admin_user)
        old_asset = MediaAsset.upload!("test/files/jpg/test.jpg")
        delete_auth media_asset_path(old_asset), admin
        assert_equal("deleted", old_asset.reload.status)

        new_asset = MediaAsset.upload!("test/files/jpg/test.jpg")
        assert_not_equal(old_asset.id, new_asset.id)
        delete_auth media_asset_path(old_asset), admin

        assert_redirected_to old_asset
        assert_equal("deleted", old_asset.reload.status)
        assert_equal("active", new_asset.reload.status)
        assert_equal([true] * new_asset.variants.size, new_asset.variants.map { |variant| File.exist?("#{@temp_dir}#{variant.file_path}") })
      end

      should "fail for non-admins" do
        @media_asset = create(:media_asset)
        delete_auth media_asset_path(@media_asset), create(:user)

        assert_response 403
      end

      should "be rate limited" do
        freeze_time
        Danbooru.config.stubs(:rate_limits_enabled?).returns(true)
        MediaAsset.any_instance.stubs(:trash!)
        @media_asset = create(:media_asset)
        login_as(create(:admin_user))

        10.times do
          delete media_asset_path(@media_asset)
          assert_redirected_to @media_asset
        end

        delete media_asset_path(@media_asset)
        assert_response 429
      end
    end
  end
end
