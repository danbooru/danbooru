require "test_helper"

class IqdbQueriesControllerTest < ActionDispatch::IntegrationTest
  context "The iqdb controller" do
    setup do
      @user = create(:user)
      @post = as(@user) { create(:post) }
      Danbooru.config.stubs(:iqdb_url).returns("http://localhost:5588")
    end

    should "return 404 for actions that don't exist" do
      get_auth "/iqdb_queries/preview", @user
      assert_response 404
    end

    context "show action" do
      context "for a file that makes a program call a blocked syscall" do
        should "show an error, log the search, and quarantine the file" do
          ExifTool.any_instance.stubs(:metadata).raises(ExternalCommand::SyscallError, "exiftool called a blocked syscall")
          Rails.logger.stubs(:error)
          Rails.logger.expects(:error).with { |message| message.start_with?("IQDB search by user ##{@user.id} (#{@user.name}) was blocked by the sandbox: exiftool called a blocked syscall") }

          file = Rack::Test::UploadedFile.new(Rails.root.join("test/files/jpg/test.jpg"))
          post_auth iqdb_queries_path, @user, params: { search: { file: file }}

          assert_response :success
          assert_select "#notice", text: /File couldn't be processed/
          assert_nothing_raised { Danbooru.config.storage_manager.open("/trash/quarantine/ecef68c44edb8a0d6a3070b5f8e8ee76.jpg") }
        end
      end

      should "show and log an error for a file that takes too long to process" do
        ExifTool.any_instance.stubs(:metadata).raises(ExternalCommand::TimeoutError, "exiftool timed out after 60 seconds")
        Rails.logger.stubs(:error)
        Rails.logger.expects(:error).with { |message| message.include?("exiftool timed out after 60 seconds") }

        file = Rack::Test::UploadedFile.new(Rails.root.join("test/files/jpg/test.jpg"))
        post_auth iqdb_queries_path, @user, params: { search: { file: file }}

        assert_response :success
        assert_select "#notice", text: /File took too long to process/
      end

      should "delete the temp files when searching for a video" do
        stub_request(:post, %r{localhost:5588/query}).to_return_json(body: [{ post_id: @post.id, score: 95.0 }])

        file = Rack::Test::UploadedFile.new(Rails.root.join("test/files/webm/test-silent-audio.webm"))
        post_auth iqdb_queries_path, @user, params: { search: { file: file }}

        assert_response :success
        assert_select "#post_#{@post.id}"
        assert_equal([], Dir.glob("#{Dir.tmpdir}/danbooru-video-preview-0f97e9a5f9493ac52aad4eee1ba28d8c-*"))
      end

      should "show an error for a TikTok video file URL that can't be downloaded" do
        url = "https://v16-webapp-prime.tiktok.com/video/tos/alisg/tos-alisg-ve-0068c800-sg/oMAQ7FPCfdpFDyzCjfcC4WIeA4EBDWJEXTT4Ii/?a=1988&bti=ODszNWYuMDE6&&bt=981&mime_type=video_mp4&expire=1794761549&ply_type=2&policy=2&signature=4c62d7d23aec94c84d7e6b028d958588&tk=tt_chain_token&btag=e000b8000"
        stub_request(:get, %r{\Ahttps://v16-webapp-prime\.tiktok\.com/video/tos/}).to_timeout

        get_auth iqdb_queries_path, @user, params: { url: url }

        assert_response :success
        assert_select "#notice", text: /Couldn't download the file from v16-webapp-prime\.tiktok\.com/
      end

      should "be rate limited" do
        Danbooru.config.stubs(:rate_limits_enabled?).returns(true)
        create(:rate_limit, action: "iqdb_queries:show", key: @user.cache_key, limited: true)

        get_auth iqdb_queries_path, @user, params: { post_id: @post.id }

        assert_response 429
      end

      should "rate limit the create action" do
        Danbooru.config.stubs(:rate_limits_enabled?).returns(true)
        create(:rate_limit, action: "iqdb_queries:create", key: @user.cache_key, limited: true)

        post_auth iqdb_queries_path(format: :json), @user, params: { search: { post_id: @post.id }}

        assert_response 429
      end

      should "not allow anonymous users to search" do
        get iqdb_queries_path, params: { post_id: @post.id }
        assert_response 403
      end

      should "not allow anonymous users to search with the API" do
        post iqdb_queries_path(format: :json), params: { search: { post_id: @post.id }}
        assert_response 403
      end

      should "render for a POST request without search params" do
        post_auth iqdb_queries_path, create(:user)
        assert_response :success
      end

      should "allow bare search params in POST requests" do
        IqdbClient.any_instance.expects(:search).with(post_id: "1").returns([])

        post_auth iqdb_queries_path(post_id: 1), create(:user)
        assert_response :success
      end

      should "ignore a search param that isn't a hash" do
        post_auth iqdb_queries_path(search: "x"), create(:user)
        assert_response :success
      end

      should "allow members to view the search page" do
        get_auth iqdb_queries_path, @user

        assert_response :success
        assert_select "form[action='#{iqdb_queries_path}'] input[name='search[url]']"
      end

      should "filter matches by the similarity param in the API" do
        @post2 = create(:post)
        stub_request(:post, %r{localhost:5588/query}).to_return_json(body: [{ post_id: @post.id, score: 95.0 }, { post_id: @post2.id, score: 20.0 }])

        get_auth iqdb_queries_path, @user, params: { url: "https://bsky.social/xrpc/com.atproto.sync.getBlob?did=did:plc:3jogsxcisdcdzwjobhxbav2w&cid=bafkreiawa4vn5k37h2mlpwuhaqmeog3hsfe3z47iot7reqxjlff6juyge4", similarity: 80 }, as: :json

        assert_response :success, response.body.first(600)
        assert_equal([@post.id], response.parsed_body.pluck("post_id"))
      end

      should "work for a blog on a custom domain" do
        stub_request(:post, %r{localhost:5588/query}).to_return_json(body: [{ post_id: @post.id, score: 95.0 }])
        stub_request(:get, "https://blog.kakaocdn.net/dn/S2xgM/btsdPLPqB9a/dE5Z7C9TuybOkAUOL0btf0/img.jpg").to_return(body: Rails.root.join("test/files/jpg/test.jpg").binread, headers: { "Content-Type": "image/jpeg" })

        get_auth iqdb_queries_path, @user, params: { url: "https://panchokworkshop.com/520" }, as: :json

        assert_response :success
        assert_equal([@post.id], response.parsed_body.pluck("post_id"))
      end

      should "return 400 for search params that aren't strings or integers" do
        get_auth iqdb_queries_path, @user, params: { search: { post_id: [@post.id] }}, as: :json
        assert_response 400
        assert_equal("post_id has an invalid value", response.parsed_body["message"])

        get_auth iqdb_queries_path, @user, params: { search: { post_id: @post.id, limit: ["1"] }}, as: :json
        assert_response 400

        get_auth iqdb_queries_path, @user, params: { search: { url: { a: 1 }}}, as: :json
        assert_response 400

        post_auth iqdb_queries_path, @user, params: { search: { post_id: true }}, headers: { "X-Http-Method-Override": "GET" }, as: :json
        assert_response 400
      end

      should "return 400 for a file param that isn't an uploaded file" do
        get_auth iqdb_queries_path, @user, params: { search: { file: "#<ActionDispatch::Http::UploadedFile:0x00007f30e4bc9cf8>", post_id: @post.id }}
        assert_response 400

        post_auth iqdb_queries_path(format: :json), @user, params: { search: { file: "abc" }}
        assert_response 400
        assert_equal("file must be an uploaded file", response.parsed_body["message"])
      end

      should "return 400 for a limit param that isn't a number" do
        get_auth iqdb_queries_path, @user, params: { search: { post_id: @post.id, limit: "abc" }}, as: :json
        assert_response 400
        assert_equal("limit must be a number", response.parsed_body["message"])

        get_auth iqdb_queries_path, @user, params: { search: { post_id: @post.id, limit: "0x1f" }}, as: :json
        assert_response 400
      end

      should "accept limit params that are integers or have leading zeros" do
        stub_request(:post, %r{localhost:5588/query}).to_return_json(body: [{ post_id: @post.id, score: 95.0 }])

        get_auth iqdb_queries_path, @user, params: { search: { hash: "abc", limit: "08" }}, as: :json
        assert_response :success

        post_auth iqdb_queries_path, @user, params: { search: { hash: "abc", limit: 8 }}, headers: { "X-Http-Method-Override": "GET" }, as: :json
        assert_response :success
      end

      should "return 400 for a similarity param that isn't a number" do
        get_auth iqdb_queries_path, @user, params: { post_id: @post.id, similarity: "abc" }, as: :json
        assert_response 400
        assert_equal("similarity must be a number", response.parsed_body["message"])

        get_auth iqdb_queries_path, @user, params: { post_id: @post.id, similarity: ["80"] }, as: :json
        assert_response 400

        get_auth iqdb_queries_path, @user, params: { post_id: @post.id, search: { similarity: { a: 1 }}}, as: :json
        assert_response 400
      end

      should "ignore a high_similarity param that isn't a number" do
        stub_request(:post, %r{localhost:5588/query}).to_return_json(body: [{ post_id: @post.id, score: 95.0 }])

        get_auth iqdb_queries_path, @user, params: { url: "https://bsky.social/xrpc/com.atproto.sync.getBlob?did=did:plc:3jogsxcisdcdzwjobhxbav2w&cid=bafkreiawa4vn5k37h2mlpwuhaqmeog3hsfe3z47iot7reqxjlff6juyge4", high_similarity: { a: 1 }}
        assert_response :success

        get_auth iqdb_queries_path, @user, params: { url: "https://bsky.social/xrpc/com.atproto.sync.getBlob?did=did:plc:3jogsxcisdcdzwjobhxbav2w&cid=bafkreiawa4vn5k37h2mlpwuhaqmeog3hsfe3z47iot7reqxjlff6juyge4", high_similarity: ["80"] }
        assert_response :success
      end

      should "ignore unknown search params" do
        get_auth iqdb_queries_path, @user, params: { search: { order: "nonsense" }}, as: :json
        assert_response :success

        get_auth iqdb_queries_path, @user, params: { search: { foo: { a: 1 }}}, as: :json
        assert_response :success
      end

      context "with a url parameter" do
        should "use the URL as-is for an image URL" do
          stub_request(:post, %r{localhost:5588/query}).to_return_json(body: [{ post_id: @post.id, score: 95.0 }])

          get_auth iqdb_queries_path, @user, params: { url: "https://bsky.social/xrpc/com.atproto.sync.getBlob?did=did:plc:3jogsxcisdcdzwjobhxbav2w&cid=bafkreiawa4vn5k37h2mlpwuhaqmeog3hsfe3z47iot7reqxjlff6juyge4" }

          assert_response :success
          assert_select("#post_#{@post.id}")
        end

        context "for a page URL that has a single image" do
          should "download the image from the page" do
            stub_request(:post, %r{localhost:5588/query}).to_return_json(body: [{ post_id: @post.id, score: 95.0 }])

            get_auth iqdb_queries_path, @user, params: { url: "https://bsky.app/profile/ixy.bsky.social/post/3kkvo4d4jd32g" }

            assert_response :success
            assert_select("#post_#{@post.id}")
          end

          should "download the image from the page for a URL without a scheme" do
            stub_request(:post, %r{localhost:5588/query}).to_return_json(body: [{ post_id: @post.id, score: 95.0 }])

            get_auth iqdb_queries_path, @user, params: { url: "bsky.app/profile/ixy.bsky.social/post/3kkvo4d4jd32g" }

            assert_response :success
            assert_select("#post_#{@post.id}")
          end
        end

        should "return an error if the url has multiple images" do
          skip "Twitter credentials not available" unless Source::Extractor::Twitter.enabled?

          stub_request(:post, %r{localhost:5588/query}).to_return_json(body: [])
          get_auth iqdb_queries_path, @user, params: { url: "https://twitter.com/fatfatpankocat/status/1763401033680576982" }

          assert_response :success
          assert_select ".post-gallery", /No posts found/
          assert_select "#notice", /.* has multiple images/
        end

        should "return an error if the url doesn't have any images" do
          skip "Twitter credentials not available" unless Source::Extractor::Twitter.enabled?

          stub_request(:post, %r{localhost:5588/query}).to_return_json(body: [])
          get_auth iqdb_queries_path, @user, params: { url: "https://twitter.com/dril/status/384408932061417472" }

          assert_response :success
          assert_select ".post-gallery", /No posts found/
          assert_select "#notice", /.* has no images/
        end

        should "return an error if the url points to a prohibited IP" do
          get_auth iqdb_queries_path, @user, params: { url: "http://0.0.0.0/test.jpg" }

          assert_response :success
          assert_select ".post-gallery", /No posts found/
          assert_select "#notice", "Couldn't download the file from 0.0.0.0 (connection failed)"
        end

        should "return an error if the url is a webpage from an unsupported site" do
          get_auth iqdb_queries_path, @user, params: { url: "https://example.com" }

          assert_response :success
          assert_select ".post-gallery", /No posts found/
          assert_select "#notice", /example.com is not a supported site/
        end

        should "return an error if the url without a scheme is a webpage from an unsupported site" do
          get_auth iqdb_queries_path, @user, params: { url: "example.com" }

          assert_response :success
          assert_select ".post-gallery", /No posts found/
          assert_select "#notice", /example.com is not a supported site/
        end

        should "return an error if the url is not a valid absolute url" do
          get_auth iqdb_queries_path, @user, params: { url: "/test.jpg" }

          assert_response :success
          assert_select ".post-gallery", /No posts found/
          assert_select "#notice", /is an invalid URL/
        end

        should "return an error for URLs that aren't HTTP" do
          get_auth iqdb_queries_path(format: :json, search: { url: "ftp://a.com/b.jpg" }), @user
          assert_response 422
          assert_match(/is an invalid URL/, response.parsed_body["message"])

          get_auth iqdb_queries_path(format: :json, search: { url: "file:///etc/hostname" }), @user
          assert_response 422
          assert_match(/is an invalid URL/, response.parsed_body["message"])
        end
      end

      context "with a post_id parameter" do
        should "render a response" do
          @matches = [{ post_id: @post.id, score: 95.0 }]
          stub_request(:post, %r{localhost:5588/query}).to_return_json(body: @matches)

          # Make the call to `@post.file(:preview)` work.
          Post.any_instance.stubs(:file).returns(File.open("test/files/jpg/test.jpg"))

          get_auth iqdb_queries_path, @user, params: { post_id: @post.id }

          assert_response :success
          assert_select("#post_#{@post.id}")
        end

        should "render a response for /posts/:id/similar" do
          stub_request(:post, %r{localhost:5588/query}).to_return_json(body: [{ post_id: @post.id, score: 95.0 }])
          Post.any_instance.stubs(:file).returns(File.open("test/files/jpg/test.jpg"))

          get_auth post_similar_path(@post), @user

          assert_response :success
          assert_select("#post_#{@post.id}")
        end

        should "ignore unknown search params" do
          stub_request(:post, %r{localhost:5588/query}).to_return_json(body: [{ post_id: @post.id, score: 95.0 }])
          Post.any_instance.stubs(:file).returns(File.open("test/files/jpg/test.jpg"))

          get_auth iqdb_queries_path, @user, params: { search: { post_id: @post.id, foo: "x" }}

          assert_response :success
          assert_select("#post_#{@post.id}")
        end

        should "not search for a post the user can't see" do
          @post.update_columns(is_banned: true) # rubocop:disable Rails/SkipsModelValidations

          get_auth iqdb_queries_path, @user, params: { post_id: @post.id }

          assert_response 403
          assert_not_requested(:post, %r{localhost:5588/query})
        end

        should "find nothing for a Flash post" do
          @flash_post = as(@user) { create(:post, file_ext: "swf", media_asset: build(:media_asset, file_ext: "swf")) }

          get_auth iqdb_queries_path, @user, params: { post_id: @flash_post.id }

          assert_response :success
          assert_select ".post-gallery", /No posts found/
        end
      end

      context "with a media_asset_id parameter" do
        should "find nothing for a Flash file" do
          @media_asset = create(:media_asset, file_ext: "swf")

          get_auth iqdb_queries_path, @user, params: { search: { media_asset_id: @media_asset.id }}

          assert_response :success
          assert_select ".post-gallery", /No posts found/
        end

        should "not search for a media asset the user can't see" do
          @post.update_columns(is_banned: true) # rubocop:disable Rails/SkipsModelValidations

          get_auth iqdb_queries_path, @user, params: { media_asset_id: @post.media_asset.id }

          assert_response 403
          assert_not_requested(:post, %r{localhost:5588/query})
        end
      end

      context "with a file parameter" do
        should "render a response" do
          @matches = [{ post_id: @post.id, score: 90.0 }]
          stub_request(:post, %r{localhost:5588/query}).to_return_json(body: @matches)

          file = Rack::Test::UploadedFile.new("test/files/jpg/test.jpg")
          post_auth iqdb_queries_path(format: :json), @user, params: { search: { file: file }}

          assert_response :success
          assert_equal([{ post_id: @post.id, score: 81.0, post: as(@user) { @post.as_json }}.with_indifferent_access], response.parsed_body)
        end

        should "show an error when IQDB can't be reached" do
          stub_request(:post, %r{localhost:5588/query}).to_raise(HTTP::ConnectionError)

          file = Rack::Test::UploadedFile.new("test/files/jpg/test.jpg")
          post_auth iqdb_queries_path, @user, params: { search: { file: file }}

          assert_response :success
          assert_select "#notice", "IQDB is unavailable. Try again later."
        end

        should "fail for an image that is too large before decoding it" do
          MediaFile::Image.any_instance.stubs(:dimensions).returns([50_000, 50_000])
          MediaFile::Image.any_instance.expects(:preview!).never

          file = Rack::Test::UploadedFile.new("test/files/png/test.png")
          post_auth iqdb_queries_path, @user, params: { search: { file: file }}

          assert_response :success
          assert_select "#notice", /Image resolution is too large/
          assert_not_requested(:post, %r{localhost:5588/query})
        end

        should "fail for a corrupt image" do
          file = Rack::Test::UploadedFile.new("test/files/png/test-corrupt.png")
          post_auth iqdb_queries_path, @user, params: { search: { file: file }}

          assert_response :success
          assert_select "#notice", /File is corrupt/
          assert_not_requested(:post, %r{localhost:5588/query})

          file = Rack::Test::UploadedFile.new("test/files/png/test-corrupt.png")
          post_auth iqdb_queries_path(format: :json), @user, params: { search: { file: file }}

          assert_response 422
          assert_equal("File is corrupt", response.parsed_body["message"])
        end

        should "fail for an invalid ugoira" do
          file = Rack::Test::UploadedFile.new("test/files/ugoira/ugoira-compressed.zip")
          post_auth iqdb_queries_path, @user, params: { search: { file: file }}

          assert_response :success
          assert_select "#notice", /ugoira must not be compressed/
          assert_not_requested(:post, %r{localhost:5588/query})
        end
      end

      should "show an error in the upload page's similar images when IQDB can't be reached" do
        stub_request(:post, %r{localhost:5588/query}).to_raise(HTTP::ConnectionError)

        get_auth iqdb_queries_path(format: :js), @user, xhr: true, params: { search: { hash: "abc" }}

        assert_response 503
      end

      should "show the matches on the upload page" do
        stub_request(:post, %r{localhost:5588/query}).to_return_json(body: [{ post_id: @post.id, score: 100.0 }])

        get_auth iqdb_queries_path(format: :js), @user, xhr: true, params: { search: { hash: "abc", similarity: 50, high_similarity: 70 }}

        assert_response :success
        assert_match(/#iqdb-similar.*post_#{@post.id}/m, response.body)
        assert_match(/similar-tab/, response.body)
        assert_match(/upload-duplicate-warning/, response.body)
      end

      should "return an error in the API when IQDB can't be reached" do
        stub_request(:post, %r{localhost:5588/query}).to_raise(HTTP::ConnectionError)

        get_auth iqdb_queries_path(format: :json), @user, params: { search: { hash: "abc" }}

        assert_response 503
        assert_equal(false, response.parsed_body["success"])
        assert_equal("IQDB is unavailable. Try again later.", response.parsed_body["message"])

        get_auth iqdb_queries_path(format: :xml), @user, params: { search: { hash: "abc" }}

        assert_response 503
      end

      should "return an error in the API when IQDB rejects the request" do
        stub_request(:post, %r{localhost:5588/query}).to_return_json(status: 500, body: { exception: "iqdb::param_error", message: "Invalid hash (hash=abc)" })

        get_auth iqdb_queries_path(format: :json), @user, params: { search: { hash: "abc" }}

        assert_response 422
        assert_equal(false, response.parsed_body["success"])
        assert_equal("IQDB error: Invalid hash (hash=abc)", response.parsed_body["message"])
      end

      should "return a server error in the API when IQDB fails on its own" do
        stub_request(:post, %r{localhost:5588/query}).to_return_json(status: 500, body: { exception: "std::runtime_error", message: "database disk image is malformed" })

        get_auth iqdb_queries_path(format: :json), @user, params: { search: { hash: "abc" }}

        assert_response 503
        assert_equal("IQDB is unavailable. Try again later.", response.parsed_body["message"])
      end
    end
  end
end
