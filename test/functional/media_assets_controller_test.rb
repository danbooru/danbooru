require "test_helper"

class MediaAssetsControllerTest < ActionDispatch::IntegrationTest
  context "The media assets controller" do
    context "index action" do
      setup do
        @media_asset = create(:media_asset)
      end

      should "render" do
        get media_assets_path, as: :json

        assert_response :success
      end

      should "return 422 for a min_score param that isn't an integer" do
        get media_assets_path, params: { search: { ai_tags_match: "solo", min_score: ["1", "2"] }}, as: :json
        assert_response 422
        assert_equal("min_score must be an integer", response.parsed_body["message"])

        get media_assets_path, params: { search: { ai_tags_match: "solo", min_score: { a: "1" }}}, as: :json
        assert_response 422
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
    end

    context "show action" do
      setup do
        @user1 = create(:user)
        @user2 = create(:user)
        @upload1 = create(:completed_source_upload, uploader: @user1)
        @upload2 = create(:completed_source_upload, uploader: @user2, upload_media_assets: [build(:upload_media_asset, media_asset: @upload1.media_assets.first)])
      end

      should "render" do
        @media_asset = create(:media_asset)
        @ai_tags = create_list(:ai_tag, 10, media_asset: @media_asset)

        get media_asset_path(@media_asset)

        assert_response :success
      end

      should "show the delete file link at the end of the menu for admins" do
        @media_asset = create(:media_asset)

        get_auth media_asset_path(@media_asset), create(:admin_user)

        assert_select ".popup-menu-content li:last-child a[data-method=delete][href=?]", media_asset_path(@media_asset), text: /Delete file/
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

      should "only show the old image of a replaced post to approvers after the post is banned and expunged" do
        @replacement = create(:post_replacement)
        @old_asset = @replacement.old_media_asset
        @post = @replacement.post.reload
        @post.ban!(create(:approver))

        MediaAsset::Variant.any_instance.stubs(:trash_file!)
        @post.expunge!(create(:admin_user))

        get media_asset_path(@old_asset), as: :json
        assert_response :success
        assert_nil(response.parsed_body[:md5])
        assert_nil(response.parsed_body[:variants])

        get_auth media_asset_path(@old_asset), create(:approver), as: :json
        assert_equal(@old_asset.md5, response.parsed_body[:md5])
      end

      context "for the image of a banned post" do
        setup do
          Danbooru.config.stubs(:private_image_key).returns("secret")
          @asset = create(:media_asset, md5: "d34e4cf0a437a5d65f8e82b7bcd02606")
          @post = create(:post, md5: @asset.md5, media_asset: @asset)
          @approver = create(:approver)
          @post.ban!(@approver)
        end

        should "sign the image URLs for users who can see the post" do
          travel_to(Time.utc(2026, 12, 22, 12, 1)) do
            get_auth media_asset_path(@asset), @approver, as: :json
          end

          expires_at = Time.utc(2026, 12, 22, 12, 35).to_i
          signature = OpenSSL::HMAC.hexdigest("SHA256", "secret", "#{@approver.id}/#{@asset.md5}/#{expires_at}")
          url = "https://www.example.com/data/original/d3/4e/#{@asset.md5}.jpg?key=#{expires_at}-#{signature}&uid=#{@approver.id}"
          assert_equal(url, response.parsed_body[:variants].last[:url])
        end

        should "sign the image URLs on the post page" do
          get_auth post_path(@post), @approver

          assert_response :success
          assert_select "#image[src*='&uid=#{@approver.id}']"
          assert_select "#post-option-download a[href*='?download=1&key=']"
        end

        should "not sign the image URLs after the post is unbanned" do
          @post.unban!(@approver)
          get_auth media_asset_path(@asset), @approver, as: :json

          assert_equal("https://www.example.com/data/original/d3/4e/#{@asset.md5}.jpg", response.parsed_body[:variants].last[:url])
        end

        should "not sign the image URLs in the comments feed for users who can't see the post" do
          create(:comment, post: @post)
          get comments_path(format: :atom)

          assert_response :success
          assert_no_match(/key=/, response.body)
        end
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
