require "test_helper"

class SourcesControllerTest < ActionDispatch::IntegrationTest
  context "The sources controller" do
    setup do
      @user = create(:user)
    end

    context "show action" do
      should "not allow anonymous users" do
        get source_path, params: { url: "https://twitter.com/ttguweiz/status/1794358058526892509" }
        assert_response 403
      end

      should "not allow anonymous users with the API" do
        get source_path(format: :json), params: { url: "https://twitter.com/ttguweiz/status/1794358058526892509" }
        assert_response 403
      end

      should "work for a pixiv URL" do
        get_auth source_path, @user, params: { url: "http://www.pixiv.net/member_illust.php?mode=medium&illust_id=14901720", format: "json" }
        assert_response :success
      end

      should "work for a direct twitter URL with referer" do
        get_auth source_path, @user, params: {
          url: "https://pbs.twimg.com/media/B4HSEP5CUAA4xyu.png:large",
          ref: "https://twitter.com/nounproject/status/540944400767922176",
          format: "json",
        }

        assert_response :success
      end

      should "not send requests to unknown sites" do
        get_auth source_path, @user, params: { url: "https://artgerm.com/dc-comics-b", format: "json" }

        assert_response :success
        assert_equal(["https://artgerm.com/dc-comics-b"], response.parsed_body["image_urls"])
        assert_nil(response.parsed_body.dig("artist", "display_name"))
      end

      should "not follow redirects to unknown sites" do
        # https://artgerm.myportfolio.com/dc-comics-b -> https://artgerm.com/dc-comics-b
        get_auth source_path, @user, params: { url: "https://artgerm.myportfolio.com/dc-comics-b", format: "json" }

        assert_response :success
        assert_equal([], response.parsed_body["image_urls"])
        assert_nil(response.parsed_body.dig("artist", "display_name"))
      end

      context "for the source of an upload" do
        setup do
          @url = "https://artgerm.com/dc-comics-b"
          @upload_media_asset = create(:upload_media_asset, source_url: "https://cdn.myportfolio.com/3a87c4599bde55ea6e62b2756c9e48ab/2eed3dd0-3ebb-4159-a8e5-f5ce67f1a579_rw_1200.jpg?h=77e1683694d802138968384e1e2d9648", page_url: @url)
          @uploader = @upload_media_asset.upload.uploader
        end

        should "allow unknown sites for the uploader" do
          get_auth source_path, @uploader, params: { url: @url, upload_media_asset_id: @upload_media_asset.id, format: "json" }

          assert_response :success
          assert_equal("Stanley Artgerm Lau", response.parsed_body.dig("artist", "display_name"))
          assert_equal("DC Comics 3", response.parsed_body.dig("artist_commentary", "title"))
        end

        should "not allow other users to use the upload" do
          get_auth source_path, @user, params: { url: @url, upload_media_asset_id: @upload_media_asset.id, format: "json" }

          assert_response 404
        end

        should "not allow unknown sites for a different URL" do
          get_auth source_path, @uploader, params: { url: "https://panchokworkshop.com/520", upload_media_asset_id: @upload_media_asset.id, format: "json" }

          assert_response :success
          assert_equal(["https://panchokworkshop.com/520"], response.parsed_body["image_urls"])
          assert_nil(response.parsed_body.dig("artist", "display_name"))
        end

        should "not allow unknown sites with a different referer" do
          get_auth source_path, @uploader, params: { url: @url, ref: "https://panchokworkshop.com/520", upload_media_asset_id: @upload_media_asset.id, format: "json" }

          assert_response :success
          assert_equal([@url], response.parsed_body["image_urls"])
          assert_nil(response.parsed_body.dig("artist", "display_name"))
        end

        should "return 404 for an upload that doesn't exist" do
          get_auth source_path, @uploader, params: { url: @url, upload_media_asset_id: "0", format: "json" }
          assert_response 404

          get_auth source_path, @uploader, params: { url: @url, upload_media_asset_id: ["1"], format: "json" }
          assert_response 404
        end
      end

      context "for the source of a post" do
        setup do
          @url = "https://artgerm.com/dc-comics-b"
          @post = create(:post, source: @url)
        end

        should "allow unknown sites" do
          get_auth source_path, @user, params: { url: @url, post_id: @post.id, format: "json" }

          assert_response :success
          assert_equal("Stanley Artgerm Lau", response.parsed_body.dig("artist", "display_name"))
          assert_equal("DC Comics 3", response.parsed_body.dig("artist_commentary", "title"))
        end

        should "not allow unknown sites for a different URL" do
          get_auth source_path, @user, params: { url: "https://panchokworkshop.com/520", post_id: @post.id, format: "json" }

          assert_response :success
          assert_equal(["https://panchokworkshop.com/520"], response.parsed_body["image_urls"])
          assert_nil(response.parsed_body.dig("artist", "display_name"))
        end

        should "not allow unknown sites with a different referer" do
          get_auth source_path, @user, params: { url: @url, ref: "https://panchokworkshop.com/520", post_id: @post.id, format: "json" }

          assert_response :success
          assert_equal([@url], response.parsed_body["image_urls"])
          assert_nil(response.parsed_body.dig("artist", "display_name"))
        end

        should "not allow unknown sites if the user can't see the post" do
          @post.update_columns(is_banned: true)
          get_auth source_path, @user, params: { url: @url, post_id: @post.id, format: "json" }

          assert_response :success
          assert_equal([@url], response.parsed_body["image_urls"])
          assert_nil(response.parsed_body.dig("artist", "display_name"))
        end

        should "return 404 for a post that doesn't exist" do
          get_auth source_path, @user, params: { url: @url, post_id: "0", format: "json" }
          assert_response 404

          get_auth source_path, @user, params: { url: @url, post_id: [@post.id], format: "json" }
          assert_response 404
        end
      end

      should "work for a HTML response without a URL" do
        get_auth source_path, @user

        assert_response :success
      end

      should "work for a HTML response with a URL" do
        get_auth source_path, @user, params: { url: "https://twitter.com/ttguweiz/status/1794358058526892509" }

        assert_response :success
      end

      should "work for a HTML response with mode=json" do
        get_auth source_path, @user, params: { url: "https://twitter.com/ttguweiz/status/1794358058526892509", mode: "json" }

        assert_response :success
      end

      should "work for a HTML response with mode=test" do
        get_auth source_path, @user, params: { url: "https://twitter.com/ttguweiz/status/1794358058526892509", mode: "test" }

        assert_response :success
      end

      should "show the file size for mode=test when the server doesn't send a Content-Length" do
        get_auth source_path, @user, params: { url: "https://img-sketch.pixiv.net/uploads/user_icon/file/7715599/6647008392636698519.jpg", mode: "test" }

        assert_response :success
        assert_includes(response.body, "{ file_size: 301_545 }")
      end

      should "show the uncompressed file size for mode=test when the server gzips the file" do
        get_auth source_path, @user, params: { url: "https://s.pinimg.com/favicon.ico", mode: "test" }

        assert_response :success
        assert_includes(response.body, "{ file_size: 1_150 }")
      end
    end
  end
end
