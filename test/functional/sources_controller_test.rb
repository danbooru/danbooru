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

      should "return 400 for url and ref params that aren't strings" do
        get_auth source_path, @user, params: { url: ["https://example.com"], format: "json" }
        assert_response 400

        get_auth source_path, @user, params: { url: { a: "https://example.com" }, format: "json" }
        assert_response 400

        get_auth source_path, @user, params: { url: "https://example.com", ref: ["https://example.com"], format: "json" }
        assert_response 400

        get_auth source_path, @user, params: { url: "https://example.com", ref: { a: "https://example.com" }, format: "json" }
        assert_response 400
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
        get_auth source_path, @user, params: { url: "https://panchokworkshop.com/520", format: "json" }

        assert_response :success
        assert_equal(["https://panchokworkshop.com/520"], response.parsed_body["image_urls"])
        assert_nil(response.parsed_body.dig("artist", "display_name"))
      end

      should "not follow redirects to unknown sites" do
        # https://artgerm.myportfolio.com/dc-comics-b -> https://artgerm.com/dc-comics-b
        get_auth source_path, @user, params: { url: "https://artgerm.myportfolio.com/dc-comics-b", format: "json" }

        assert_response :success
        assert_equal([], response.parsed_body["image_urls"])
        assert_nil(response.parsed_body.dig("artist", "display_name"))
      end

      should "work for a Reddit comment URL when Reddit can't be reached" do
        stub_request(:get, "https://www.reddit.com/comments/1cruel0.json").to_timeout

        get_auth source_path, @user, params: { url: "https://www.reddit.com/r/BocchiTheRock/comments/1cruel0/comment/l43980q/", format: "json" }

        assert_response :success
        assert_equal([], response.parsed_body["image_urls"])
        assert_nil(response.parsed_body.dig("artist", "username"))
      end

      should "return no commentary for a Grafolio link that isn't a project" do
        get_auth source_path, @user, params: { url: "https://grafolio.ogq.me/profile/리니/projects", format: "json" }

        assert_response :success
        assert_nil(response.parsed_body.dig("artist_commentary", "description"))
      end

      should "return no commentary for a Naver Cafe link that isn't an article" do
        get_auth source_path, @user, params: { url: "https://cafe.naver.com/ca-fe/cafes/27842958/members/Iep9BEdfIxd759MU7JgtSg", format: "json" }

        assert_response :success
        assert_nil(response.parsed_body.dig("artist_commentary", "description"))
      end

      should "return the original Google image when the referer is an unknown site" do
        get_auth source_path, @user, params: { url: "https://lh3.googleusercontent.com/C6yBYozE1sXc9o_jsrh29_AYQ6ffCKO-fpooQ5nwuu7FSgQvdGtfSbcJVBUGSDi1VXE9TqYT2g=w600", ref: "https://example.com/page", format: "json" }

        assert_response :success
        assert_equal(["https://lh3.googleusercontent.com/C6yBYozE1sXc9o_jsrh29_AYQ6ffCKO-fpooQ5nwuu7FSgQvdGtfSbcJVBUGSDi1VXE9TqYT2g=d"], response.parsed_body["image_urls"])
      end

      should "work for a Google image with a Blogger post as the referer" do
        stub_request(:any, /blogger|blogspot|googleapis/).to_timeout
        ref = "https://benbotport.blogspot.com/2011/06/mass-effect-2.html"

        get_auth source_path, @user, params: { url: "https://lh3.googleusercontent.com/C6yBYozE1sXc9o_jsrh29_AYQ6ffCKO-fpooQ5nwuu7FSgQvdGtfSbcJVBUGSDi1VXE9TqYT2g=s0", ref: ref, format: "json" }

        assert_response :success
        assert_equal(["https://lh3.googleusercontent.com/C6yBYozE1sXc9o_jsrh29_AYQ6ffCKO-fpooQ5nwuu7FSgQvdGtfSbcJVBUGSDi1VXE9TqYT2g=d"], response.parsed_body["image_urls"])
        assert_equal(ref, response.parsed_body["page_url"])
      end

      context "for the source of an upload" do
        setup do
          @url = "https://panchokworkshop.com/520"
          @upload_media_asset = create(:upload_media_asset, source_url: "https://blog.kakaocdn.net/dn/S2xgM/btsdPLPqB9a/dE5Z7C9TuybOkAUOL0btf0/img.jpg", page_url: @url)
          @uploader = @upload_media_asset.upload.uploader
        end

        should "allow unknown sites for the uploader" do
          get_auth source_path, @uploader, params: { url: @url, upload_media_asset_id: @upload_media_asset.id, format: "json" }

          assert_response :success
          assert_equal("거친펜촉", response.parsed_body.dig("artist", "display_name"))
          assert_equal("202110 Mask", response.parsed_body.dig("artist_commentary", "title"))
        end

        should "not allow other users to use the upload" do
          get_auth source_path, @user, params: { url: @url, upload_media_asset_id: @upload_media_asset.id, format: "json" }

          assert_response 404
        end

        should "not allow unknown sites for a different URL" do
          get_auth source_path, @uploader, params: { url: "https://panchokworkshop.com/519", upload_media_asset_id: @upload_media_asset.id, format: "json" }

          assert_response :success
          assert_equal(["https://panchokworkshop.com/519"], response.parsed_body["image_urls"])
          assert_nil(response.parsed_body.dig("artist", "display_name"))
        end

        should "not allow unknown sites with a different referer" do
          get_auth source_path, @uploader, params: { url: @url, ref: "https://panchokworkshop.com/519", upload_media_asset_id: @upload_media_asset.id, format: "json" }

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
          @url = "https://panchokworkshop.com/520"
          @post = create(:post, source: @url)
        end

        should "allow unknown sites" do
          get_auth source_path, @user, params: { url: @url, post_id: @post.id, format: "json" }

          assert_response :success
          assert_equal("거친펜촉", response.parsed_body.dig("artist", "display_name"))
          assert_equal("202110 Mask", response.parsed_body.dig("artist_commentary", "title"))
        end

        should "not allow unknown sites for a different URL" do
          get_auth source_path, @user, params: { url: "https://panchokworkshop.com/519", post_id: @post.id, format: "json" }

          assert_response :success
          assert_equal(["https://panchokworkshop.com/519"], response.parsed_body["image_urls"])
          assert_nil(response.parsed_body.dig("artist", "display_name"))
        end

        should "not allow unknown sites with a different referer" do
          get_auth source_path, @user, params: { url: @url, ref: "https://panchokworkshop.com/519", post_id: @post.id, format: "json" }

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

      context "as a web page" do
        setup do
          @url = "https://panchokworkshop.com/520"
          @post = create(:post, source: @url)
        end

        should "show the artist, commentary, images, and page of the source" do
          get_auth source_path, @user, params: { url: @url, post_id: @post.id }

          assert_response :success
          assert_select "a[href='https://panchokworkshop.com']", text: "거친펜촉"
          assert_select ".prose h6", text: "202110 Mask"
          assert_select ".prose p", text: "2023"
          assert_select "a.chip-primary", text: "그림방송"
          assert_select "a[href^='https://blog.kakaocdn.net/'] img[src^='https://blog.kakaocdn.net/']", count: 1
          assert_select ".prose", text: "Source: #{@url}"
        end

        should "show the source as JSON with mode=json" do
          get_auth source_path, @user, params: { url: @url, post_id: @post.id, mode: "json" }

          assert_response :success
          assert_equal("거친펜촉", JSON.parse(css_select("#a-show .whitespace-pre").text).dig("artist", "display_name"))
        end
      end

      should "work for a HTML response without a URL" do
        get_auth source_path, @user

        assert_response :success
        assert_select "input[name='url']"
        assert_select "#a-show .card", count: 1
      end

      should "work for a JS response without a URL" do
        get_auth source_path(format: :js), @user, xhr: true

        assert_response :success
      end

      should "work for a HTML response with a URL" do
        get_auth source_path, @user, params: { url: "https://twitter.com/ttguweiz/status/1794358058526892509" }

        assert_response :success
        assert_select "#a-show .prose", text: %r{Source: https://.*/ttguweiz/status/1794358058526892509}
      end

      should "show a video for a source ending in .mp4" do
        get_auth source_path(url: "https://www.example.com/video.mp4"), @user

        assert_response :success
        assert_select "#a-show video[src='https://www.example.com/video.mp4']", count: 1
        assert_select "#a-show img[src='https://www.example.com/video.mp4']", count: 0
      end

      should "work for text that isn't a URL" do
        get_auth source_path(url: "foo bar"), @user
        assert_response :success

        get_auth source_path(url: "foo bar", format: :json), @user
        assert_response :success
        assert_equal([], response.parsed_body["image_urls"])
        assert_nil(response.parsed_body["page_url"])

        get_auth source_path(url: "foo bar", format: :xml), @user
        assert_response :success
        assert_equal(0, response.parsed_body.css("image-urls image-url").size)
      end

      should "work for image URLs with timestamps that are too large" do
        discord_url = "https://cdn.discordapp.com/attachments/310653236870643712/#{"9" * 60}/image.png"
        twitter_url = "https://pbs.twimg.com/profile_banners/780804311529906176/#{"9" * 40}"

        get_auth source_path(url: discord_url), @user
        assert_response :success

        get_auth source_path(url: discord_url, format: :json), @user
        assert_response :success
        assert_equal([discord_url], response.parsed_body["image_urls"])

        get_auth source_path(url: twitter_url), @user
        assert_response :success
      end

      should "return the artist's profile URL for a site without an extractor" do
        artist = create(:artist, url_string: "https://ameblo.jp/hanauta-os")
        get_auth source_path(url: "https://ameblo.jp/hanauta-os/entry-11860045489.html", format: :json), @user

        assert_response :success
        assert_equal(["https://ameblo.jp/hanauta-os"], response.parsed_body.dig("artist", "profile_urls"))
        assert_equal([artist.id], response.parsed_body.dig("artist", "artists").pluck("id"))
      end

      should "work for a HTML response with mode=json" do
        get_auth source_path, @user, params: { url: "https://twitter.com/ttguweiz/status/1794358058526892509", mode: "json" }

        assert_response :success
        assert_select "#a-show .font-monospace", text: /"page_url": "[^"]*1794358058526892509"/
      end

      should "work for a HTML response with mode=test" do
        get_auth source_path, @user, params: { url: "https://twitter.com/ttguweiz/status/1794358058526892509", mode: "test" }

        assert_response :success
        assert_select "#a-show .font-monospace", text: /page_url: "[^"]*1794358058526892509"/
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
