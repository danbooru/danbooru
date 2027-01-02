require "test_helper"
require "zip"

class UploadsControllerTest < ActionDispatch::IntegrationTest
  context "The uploads controller" do
    should "return 404 for actions that don't exist" do
      @upload = create(:upload, uploader: create(:user))

      delete_auth "/uploads/#{@upload.id}", @upload.uploader
      assert_response 404

      put_auth "/uploads/#{@upload.id}", @upload.uploader
      assert_response 404

      get_auth "/uploads/#{@upload.id}/edit", @upload.uploader
      assert_response 404
    end

    setup do
      @user = create(:user)
    end

    context "batch action" do
      should "redirect to the new upload page" do
        get batch_uploads_path(url: "https://twitter.com/lvlln/status/567054278486151168")

        assert_redirected_to new_upload_path(url: "https://twitter.com/lvlln/status/567054278486151168")
      end
    end

    context "new action" do
      should "render" do
        get_auth new_upload_path, @user

        assert_response :success
        assert_select ".file-upload-component input[type=file]"
        assert_select ".file-upload-component input[name='upload[source]']"
      end

      should "render with an url" do
        get_auth new_upload_path(url: "https://cdn.donmai.us/original/d3/4e/d34e4cf0a437a5d65f8e82b7bcd02606.jpg"), @user

        assert_response :success
        assert_select "input[name='upload[source]'][value='https://cdn.donmai.us/original/d3/4e/d34e4cf0a437a5d65f8e82b7bcd02606.jpg']"
      end

      should "add https:// to an url without a scheme" do
        get_auth new_upload_path(url: "danbooru.donmai.us/posts/1"), @user

        assert_response :success
        assert_select "input[name='upload[source]'][value='https://danbooru.donmai.us/posts/1']"
      end

      should "make an upload that works when the bookmarklet passes a web page as the referrer" do
        get_auth new_upload_path(url: "https://example.com/a.jpg", ref: "https://example.com/page"), @user
        referer_url = css_select("input[name='upload[referer_url]']").first["value"]
        post_auth uploads_path(format: :json), @user, params: { upload: { source: "https://example.com/a.jpg", referer_url: referer_url }}

        assert_response 201
        assert_equal("https://example.com/page", response.parsed_body["referer_url"])
      end
    end

    context "index action" do
      should "return 422 for true/false params that aren't true or false" do
        get_auth uploads_path, @user, params: { search: { is_posted: "abc" }}, as: :json
        assert_response 422
        assert_equal("is_posted must be true or false", response.parsed_body["message"])
      end

      should "return 422 for an any_source_matches param that isn't a string" do
        get_auth uploads_path, @user, params: { search: { any_source_matches: ["a", "b"] }}, as: :json
        assert_response 422
        assert_equal("any_source_matches must be a string", response.parsed_body["message"])

        get_auth uploads_path, @user, params: { search: { any_source_matches: { a: "b" }}}, as: :json
        assert_response 422
      end

      should "return 422 for a min_score param that isn't an integer" do
        get_auth uploads_path, @user, params: { search: { ai_tags_match: "solo", min_score: ["1", "2"] }}, as: :json
        assert_response 422
        assert_equal("min_score must be an integer", response.parsed_body["message"])

        get_auth uploads_path, @user, params: { search: { ai_tags_match: "solo", min_score: { a: "1" }}}, as: :json
        assert_response 422
      end

      should "allow combining exif: searches in ai_tags_match" do
        upload = create(:completed_file_upload, uploader: @user)
        search = "exif:File:FileType=JPEG or exif:File:FileType=PNG"
        get_auth uploads_path, @user, params: { search: { ai_tags_match: search }}, as: :json
        assert_response :success
        assert_equal([upload.id], response.parsed_body.pluck("id"))

        get_auth uploads_path, @user, params: { search: { ai_tags_match: "exif:File:FileType exif:File:FileType=JPEG" }}, as: :json
        assert_response :success
        assert_equal([upload.id], response.parsed_body.pluck("id"))
      end

      should "not show other people's uploads to anonymous users" do
        upload = create(:completed_source_upload, uploader: @user)
        get uploads_path

        assert_response :success
        assert_select "a[href='#{upload_path(upload)}']", count: 0
      end

      should "show uploaders their own uploads" do
        upload = create(:completed_source_upload, uploader: @user)
        get_auth uploads_path, @user

        assert_response :success
        assert_select "a[href='#{upload_path(upload)}']"
      end

      should "show other people's uploads to admins" do
        upload = create(:completed_source_upload, uploader: @user)
        get_auth uploads_path, create(:admin_user)

        assert_response :success
        assert_select "a[href='#{upload_path(upload)}']"
      end

      should "keep showing only the user's uploads on /users/:id/uploads after removing blank search params" do
        upload = create(:upload, uploader: @user, status: "completed")
        create(:upload, status: "completed")

        get_auth "/users/#{@user.id}/uploads.json?search[status]=", create(:admin_user)
        assert_response :redirect

        follow_redirect!
        assert_response :success
        assert_equal([upload.id], response.parsed_body.pluck("id"))
      end

      should "return 400 for a user_id param that is an array or hash" do
        get_auth "/uploads?user_id[]", @user
        assert_response 400

        get_auth uploads_path(user_id: [@user.id]), @user
        assert_response 400

        get_auth uploads_path(user_id: { a: @user.id }), @user
        assert_response 400
      end

      should "return 404 on /users/:id/uploads if the ID isn't a whole number" do
        get_auth "/users/#{@user.id},#{create(:user).id}/uploads.json", create(:admin_user)
        assert_response 404

        get_auth "/users/#{@user.id}abc/uploads", @user
        assert_response 404
      end

      should "only link to the user's uploads if they're logged in" do
        get uploads_path
        assert_response :success
        assert_select "#subnav-my-uploads", count: 0

        get_auth uploads_path, @user
        assert_response :success
        assert_select "#subnav-my-uploads[href='#{user_uploads_path(@user)}']", count: 1
      end

      should "link to the post of an upload with one file" do
        upload = create(:completed_source_upload, uploader: @user)
        post = create(:post, media_asset: upload.media_assets.first)

        get_auth uploads_path, @user

        assert_response :success
        assert_select ".upload-preview[data-is-posted='true'] a[href='#{post_path(post)}']", text: "post ##{post.id}", count: 1
      end

      should "show how many files of an upload have been posted" do
        assets = [build(:upload_media_asset, status: "active"), build(:upload_media_asset, status: "active")]
        upload = create(:upload, uploader: @user, status: "completed", media_asset_count: 2, upload_media_assets: assets)
        post = create(:post, media_asset: assets.first.media_asset)

        get_auth uploads_path, @user

        assert_response :success
        assert_select ".upload-preview[data-is-posted='false']" do
          assert_select "a[href='#{upload_upload_media_assets_path(upload)}'] .media-asset-image-count-icon", text: "2", count: 1
          assert_select "a[href='#{posts_path(tags: "id:#{post.id}")}']", text: "1/2 posted", count: 1
        end
      end

      should "show which uploads are still loading and which have failed" do
        loading = create(:upload, uploader: @user, status: "pending")
        failed = create(:upload, uploader: @user, status: "error", error: "File not found")

        get_auth uploads_path(search: { status: "pending" }), @user
        assert_response :success
        assert_select ".upload-preview a[href='#{upload_path(loading)}'] .media-asset-placeholder", text: "Loading"

        get_auth uploads_path(search: { status: "error" }), @user
        assert_response :success
        assert_select ".upload-preview a[href='#{upload_path(failed)}'] .media-asset-placeholder", text: "Upload failed"
      end

      should "not show other users' uploads to members in the API" do
        create(:completed_source_upload, uploader: @user)
        get_auth uploads_path, create(:user), as: :json

        assert_response :success
        assert_equal([], response.parsed_body)
      end

      context "for a search" do
        setup do
          @upload = create(:completed_source_upload, uploader: @user, source: "http://example.com/foobar")
        end

        uploads = respond_to_search.as_user { @user }
        should uploads.with { [@upload] }
        should uploads.search_params(source: "http://example.com/foobar").with { @upload }
        should uploads.search_params(status: "completed").with { @upload }
        should uploads.search_params(status_like: "comp*").with { @upload }
        should uploads.search_params(status_not_eq: "completed").with { [] }
        should uploads.search_params(media_assets: { file_size: 1_000_000 }).with { @upload }
        should uploads.search_params(media_assets: { md5: "blah" }).with { [] }

        should "find uploads by any of their sources" do
          referer_upload = create(:upload, uploader: @user, source: "https://example.com/1.jpg", referer_url: "https://example.com/page")

          get_auth uploads_path(search: { any_source_matches: "http://example.com/*" }), @user, as: :json
          assert_equal([@upload.id], response.parsed_body.pluck("id"))

          get_auth uploads_path(search: { any_source_matches: "https://example.com/1.jpg" }), @user, as: :json
          assert_equal([referer_upload.id], response.parsed_body.pluck("id"))

          get_auth uploads_path(search: { any_source_matches: "*/page" }), @user, as: :json
          assert_equal([referer_upload.id], response.parsed_body.pluck("id"))
        end

        should "order uploads by ID" do
          newer_upload = create(:completed_source_upload, uploader: @user)

          get_auth uploads_path(search: { order: "id_asc" }), @user, as: :json
          assert_equal([@upload.id, newer_upload.id], response.parsed_body.pluck("id"))

          get_auth uploads_path(search: { order: "id_desc" }), @user, as: :json
          assert_equal([newer_upload.id, @upload.id], response.parsed_body.pluck("id"))
        end

        should "find uploads by their posts" do
          posted_upload = create(:completed_source_upload, uploader: @user)
          post = create(:post, media_asset: posted_upload.media_assets.first, tag_string: "touhou")

          get_auth uploads_path(search: { posts: { id: post.id }}), @user, as: :json
          assert_equal([posted_upload.id], response.parsed_body.pluck("id"))

          get_auth uploads_path(search: { posts_tags_match: "touhou" }), @user, as: :json
          assert_equal([posted_upload.id], response.parsed_body.pluck("id"))

          get_auth uploads_path(search: { has_posts: true }), @user, as: :json
          assert_equal([posted_upload.id], response.parsed_body.pluck("id"))

          get_auth uploads_path(search: { has_posts: false }), @user, as: :json
          assert_equal([@upload.id], response.parsed_body.pluck("id"))

          get_auth uploads_path(search: { is_posted: true }), @user, as: :json
          assert_equal([posted_upload.id], response.parsed_body.pluck("id"))

          get_auth uploads_path(search: { is_posted: false }), @user, as: :json
          assert_equal([@upload.id], response.parsed_body.pluck("id"))

          get_auth uploads_path(search: { has_posts: true }), create(:moderator_user), as: :json
          assert_equal([posted_upload.id], response.parsed_body.pluck("id"))

          get_auth uploads_path(search: { has_posts: true }), create(:user), as: :json
          assert_equal([], response.parsed_body.pluck("id"))
        end

        should "find uploads by whether they have media assets" do
          empty_upload = create(:upload, uploader: @user, source: "https://example.com")

          get_auth uploads_path(search: { has_media_assets: true }), @user, as: :json
          assert_equal([@upload.id], response.parsed_body.pluck("id"))

          get_auth uploads_path(search: { has_media_assets: false }), @user, as: :json
          assert_equal([empty_upload.id], response.parsed_body.pluck("id"))
        end

        should "not allow md5 range searches in ai_tags_match by non-moderators" do
          get_auth uploads_path(search: { ai_tags_match: "md5:>=#{"0" * 32}" }), @user, as: :json
          assert_equal([], response.parsed_body.pluck("id"))
        end

        should "allow md5 range searches in ai_tags_match by moderators" do
          get_auth uploads_path(search: { ai_tags_match: "md5:>=#{"0" * 32}" }), create(:moderator_user), as: :json
          assert_equal([@upload.id], response.parsed_body.pluck("id"))
        end
      end

      should "include the user's pending and failed uploads in the API, but not in HTML" do
        user = create(:user)
        pending = create(:upload, uploader: user, status: "pending")
        failed = create(:upload, uploader: user, status: "error", error: "File not found")

        get_auth uploads_path, user
        assert_response :success
        assert_select ".upload-preview", count: 0

        get_auth uploads_path(format: :json), user
        assert_response :success
        assert_equal([failed.id, pending.id], response.parsed_body.pluck("id"))
      end
    end

    context "show action" do
      should "not render links from user-controlled text in the error message" do
        upload = create(:upload, uploader: @user, status: "error", error: %{https://example.com/a "Danbooru staff":[https://evil.com] doesn't contain any images})

        get_auth upload_path(upload), @user
        assert_response :success
        assert_select "a[href='https://evil.com']", 0

        get_auth uploads_path(mode: "table", search: { status: "error" }), @user
        assert_response :success
        assert_select "a[href='https://evil.com']", 0
      end

      should "not show uploads to other users" do
        upload = create(:completed_source_upload, uploader: @user)
        get_auth upload_path(upload), create(:user)

        assert_response 403
      end

      should "show uploads to moderators" do
        get_auth upload_path(create(:completed_source_upload, uploader: @user)), create(:moderator_user), as: :json

        assert_response :success
        assert_equal("completed", response.parsed_body["status"])
      end

      should "render a completed source upload for the uploader" do
        upload = create(:completed_source_upload, uploader: @user)
        get_auth upload_path(upload), @user

        assert_response :success
        assert_select ".upload-container[data-media-asset-id='#{upload.media_assets.first.id}']"
      end

      should "render a completed file upload for the uploader" do
        upload = create(:completed_file_upload, uploader: @user)
        get_auth upload_path(upload), @user

        assert_response :success
        assert_select ".upload-container[data-media-asset-id='#{upload.media_assets.first.id}']"
      end

      should "render a completed upload when its media asset isn't active" do
        media_asset = create(:media_asset, status: "failed", file_ext: "jpg", image_width: 640, image_height: 480)
        upload = create(:completed_source_upload, uploader: @user, upload_media_assets: [build(:upload_media_asset, media_asset: media_asset, status: "active")])
        get_auth upload_path(upload), @user

        assert_response :success
        assert_select ".upload-container[data-media-asset-id='#{media_asset.id}']"
      end

      should "return 406 for a .js request for an upload with one file" do
        upload = create(:completed_file_upload, uploader: @user)
        get_auth upload_path(upload, format: :js), @user

        assert_response 406
      end

      should "render a failed upload" do
        upload = create(:upload, uploader: @user, status: "error", error: "Not an image or video")
        get_auth upload_path(upload), @user

        assert_response :success
        assert_select "#a-show p", text: "Error: Not an image or video."
      end

      should "render a pending upload" do
        upload = create(:upload, uploader: @user, status: "pending", source: "https://www.google.com")
        get_auth upload_path(upload), @user

        assert_response :success
        assert_select "#a-show p", text: "Processing upload..."
        assert_select "meta[http-equiv=refresh]"
      end

      should "render a processing upload" do
        upload = create(:upload, uploader: @user, status: "processing")
        get_auth upload_path(upload), @user

        assert_response :success
        assert_select "#a-show p", text: "Processing upload..."
        assert_select "meta[http-equiv=refresh]"
      end

      should "redirect a completed upload to the original post if it's a duplicate of an existing post" do
        @upload = create(:completed_file_upload, uploader: @user)
        @post = create(:post, md5: @upload.media_assets.first.md5, media_asset: @upload.media_assets.first)
        get_auth upload_path(@upload), @user

        assert_redirected_to @post
      end

      should "prefill the upload form with the URL parameters" do
        upload = create(:completed_source_upload, uploader: @user)
        get_auth upload_path(upload, post: { rating: "s" }), @user

        assert_response :success
        assert_select "#post_rating_s[checked]"
      end

      should "prefill the tags of an artist that has a tag" do
        create(:artist, name: "tagged_artist", url_string: "https://www.example.com/artist/")
        asset = build(:upload_media_asset, source_url: "https://www.example.com/artist/1.jpg", status: "active")
        upload = create(:completed_source_upload, uploader: @user, upload_media_assets: [asset])

        get_auth upload_path(upload), @user

        assert_response :success
        assert_select "textarea[name='post[tag_string]']", text: /tagged_artist/
      end

      should "redirect to the original post if it's deleted" do
        upload = create(:completed_file_upload, uploader: @user)
        post = create(:post, media_asset: upload.media_assets.first, is_deleted: true)

        get_auth upload_path(upload), @user

        assert_redirected_to post
        assert_equal("Duplicate of post ##{post.id}", flash[:notice])
      end

      should "link to a search that shows the pixel-perfect duplicates when there are several" do
        upload = create(:completed_file_upload, uploader: @user)
        pixel_hash = upload.media_assets.first.pixel_hash

        post1 = create(:post, media_asset: build(:media_asset, pixel_hash: pixel_hash))
        post2 = create(:post, media_asset: build(:media_asset, pixel_hash: pixel_hash))

        get_auth upload_path(upload), @user
        assert_response :success
        link = css_select(".upload-pixel-perfect-duplicate-warning a").find { |a| a.text == "2 other posts" }

        get_auth link["href"], @user
        assert_response :success
        assert_select "#post_#{post1.id}"
        assert_select "#post_#{post2.id}"
      end

      should "warn about image URLs from sites where the page can be uploaded instead" do
        asset = build(:upload_media_asset, source_url: "https://img.pawoo.net/media_attachments/files/001/297/997/original/c4272a09570757c2.png", status: "active")
        upload = create(:upload, uploader: @user, status: "completed", media_asset_count: 1, upload_media_assets: [asset])

        get_auth upload_path(upload), @user

        assert_response :success
        assert_select ".upload-bad-source-warning"
        assert_select ".upload-warning-details", text: /Upload the page containing the image/
      end
    end

    context "create action" do
      context "with forgery protection enabled" do
        setup do
          login_as(@user)
          ActionController::Base.allow_forgery_protection = true
        end

        teardown do
          ActionController::Base.allow_forgery_protection = false
        end

        should "fail for an XHR request without a CSRF token" do
          file = Rack::Test::UploadedFile.new("test/files/jpg/test.jpg")

          assert_no_difference("Upload.count") do
            post uploads_path(format: :json), xhr: true, params: { upload: { files: { "0" => file }}}
          end

          assert_response 403
        end

        should "succeed for an XHR request with a CSRF token" do
          get new_upload_path
          csrf_token = response.parsed_body.at("meta[name='csrf-token']")["content"]
          file = Rack::Test::UploadedFile.new("test/files/jpg/test.jpg")

          assert_difference("Upload.count", 1) do
            post uploads_path(format: :json), xhr: true, headers: { "X-CSRF-Token": csrf_token }, params: { upload: { files: { "0" => file }}}
          end

          assert_response 201
        end
      end

      should "fail if not given a file or a source" do
        assert_no_difference("Upload.count") do
          post_auth uploads_path(format: :json), @user

          assert_response 422
          assert_equal(["No file or source given"], response.parsed_body.dig("errors", "base"))
        end
      end

      should "not allow anonymous users to upload" do
        assert_no_difference("Upload.count") do
          post uploads_path(format: :json), params: { upload: { source: "https://example.com/image.jpg" }}
          assert_response 403
        end
      end

      should "not allow banned users to upload" do
        assert_no_difference("Upload.count") do
          post_auth uploads_path(format: :json), create(:banned_user), params: { upload: { source: "https://example.com/image.jpg" }}
          assert_response 403
        end
      end

      should "not allow restricted users to upload" do
        assert_no_difference("Upload.count") do
          post_auth uploads_path(format: :json), create(:restricted_user), params: { upload: { source: "https://example.com/image.jpg" }}
          assert_response 403
        end
      end

      should "fail if given both a file and source" do
        assert_no_difference("Upload.count") do
          file = Rack::Test::UploadedFile.new("test/files/jpg/test.jpg")
          source = "https://files.catbox.moe/om3tcw.webm"
          post_auth uploads_path(format: :json), @user, params: { upload: { files: { "0" => file }, source: source }}
        end

        assert_response 422
        assert_equal(["Can't give both a file and a source"], response.parsed_body.dig("errors", "base"))
      end

      should "reject a file upload with an oversized blank source" do
        file = Rack::Test::UploadedFile.new("test/files/jpg/test.jpg")

        assert_no_difference("Upload.count") do
          post_auth uploads_path(format: :json), @user, params: { upload: { files: { "0" => file }, source: " " * 2001 }}
        end

        assert_response 422
        assert_equal(["is too long (maximum is 2000 characters)"], response.parsed_body.dig("errors", "source"))
      end

      should "fail if the filename isn't valid UTF-8" do
        assert_no_difference("Upload.count") do
          file = Rack::Test::UploadedFile.new("test/files/jpg/test.jpg", original_filename: "a\xFF.jpg".b)
          post_auth uploads_path(format: :json), @user, params: { upload: { files: { "0" => file }}}
        end

        assert_response 422
        assert_equal(["'a\uFFFD.jpg' isn't a valid filename (filenames must be UTF-8)"], response.parsed_body.dig("errors", "base"))
      end

      should "fail if the filename contains a NUL byte" do
        assert_no_difference("Upload.count") do
          body = "--xyz\r\nContent-Disposition: form-data; name=\"upload[files][0]\"; filename=\"a%00b.jpg\"\r\nContent-Type: image/jpeg\r\n\r\n".b + File.binread("test/files/jpg/test.jpg") + "\r\n--xyz--\r\n".b
          post_auth uploads_path(format: :json), @user, headers: { "Content-Type": "multipart/form-data; boundary=xyz" }, params: body
        end

        assert_response 422
        assert_equal(["'a\uFFFDb.jpg' isn't a valid filename (filenames can't contain control characters)"], response.parsed_body.dig("errors", "base"))
      end

      should "treat the filename as UTF-8 regardless of its charset" do
        assert_difference("Upload.count", 1) do
          body = "--xyz\r\nContent-Disposition: form-data; name=\"upload[files][0]\"; filename*=UTF-16LE''%E3%81%82.jpg\r\nContent-Type: image/jpeg\r\n\r\n".b + File.binread("test/files/jpg/test.jpg") + "\r\n--xyz--\r\n".b
          post_auth uploads_path(format: :json), @user, headers: { "Content-Type": "multipart/form-data; boundary=xyz" }, params: body
        end

        assert_response 201
        assert_equal(["file://あ.jpg"], Upload.last.upload_media_assets.map(&:source_url))
      end

      should "fail if the filename isn't valid UTF-8 and has a charset" do
        assert_no_difference("Upload.count") do
          body = "--xyz\r\nContent-Disposition: form-data; name=\"upload[files][0]\"; filename*=ISO-8859-1''a%FF.jpg\r\nContent-Type: image/jpeg\r\n\r\n".b + File.binread("test/files/jpg/test.jpg") + "\r\n--xyz--\r\n".b
          post_auth uploads_path(format: :json), @user, headers: { "Content-Type": "multipart/form-data; boundary=xyz" }, params: body
        end

        assert_response 422
        assert_equal(["'a\uFFFD.jpg' isn't a valid filename (filenames must be UTF-8)"], response.parsed_body.dig("errors", "base"))
      end

      should "succeed if the filename has non-ASCII characters" do
        assert_difference("Upload.count", 1) do
          file = Rack::Test::UploadedFile.new("test/files/jpg/test.jpg", original_filename: "あ.jpg")
          post_auth uploads_path(format: :json), @user, params: { upload: { files: { "0" => file }}}
        end

        assert_response 201
        assert_equal(["file://あ.jpg"], Upload.last.upload_media_assets.map(&:source_url))
      end

      should "succeed if the filename has emoji joined with invisible characters" do
        assert_difference("Upload.count", 1) do
          file = Rack::Test::UploadedFile.new("test/files/jpg/test.jpg", original_filename: "👩\u200D👩\u200D👧.jpg")
          post_auth uploads_path(format: :json), @user, params: { upload: { files: { "0" => file }}}
        end

        assert_response 201
        assert_equal(["file://👩\u200D👩\u200D👧.jpg"], Upload.last.upload_media_assets.map(&:source_url))
      end

      should "fail if given an unsupported filetype" do
        file = Rack::Test::UploadedFile.new("test/files/ugoira/animation.json")
        post_auth uploads_path(format: :json), @user, params: { upload: { files: { "0" => file }}}

        assert_response 201
        assert_equal("File is not an image or video", Upload.last.error)
      end

      should "show a generic error and log the error for an unexpected error" do
        ExifTool.any_instance.stubs(:metadata).raises(NoMethodError, "undefined method 'secret_internal_detail'")
        DanbooruLogger.expects(:log).with { |error, **params| error.is_a?(NoMethodError) && params == { expected: false, upload_id: Upload.last.id, upload_media_asset_id: UploadMediaAsset.last.id } }

        create_upload!("test/files/jpg/test.jpg", user: @user)

        assert_response 201
        assert_equal("error", Upload.last.status)
        assert_equal("Unexpected error while processing the file", Upload.last.error)
        assert_equal("Unexpected error while processing the file", Upload.last.upload_media_assets.sole.error)
      end

      should "show a generic error and log the error for an unexpected error before the files are processed" do
        Upload.any_instance.stubs(:process_file_upload!).raises(NoMethodError, "undefined method 'secret_internal_detail'")
        DanbooruLogger.expects(:log).with { |error, **params| error.is_a?(NoMethodError) && params == { expected: false, upload_id: Upload.last.id } }

        create_upload!("test/files/jpg/test.jpg", user: @user)

        assert_response 201
        assert_equal("error", Upload.last.status)
        assert_equal("Unexpected error while processing the file", Upload.last.error)
      end

      should "show a readable error when generating variants in parallel fails" do
        MediaAsset.any_instance.stubs(:distribute_files!).raises(Concurrent::MultipleErrors.new([MediaFile::Image::Error.new("libvips error"), MediaFile::Image::Error.new("libvips error")]))

        create_upload!("test/files/jpg/test.jpg", user: @user)

        assert_response 201
        assert_equal("Image couldn't be processed", Upload.last.error)
      end

      should "show a readable error when an external command times out" do
        ExifTool.any_instance.stubs(:metadata).raises(ExternalCommand::TimeoutError, "exiftool timed out after 30 seconds")

        create_upload!("test/files/jpg/test.jpg", user: @user)

        assert_response 201
        assert_equal("File took too long to process", Upload.last.error)
      end

      should "mark the upload as failed for non-StandardError exceptions" do
        Upload.any_instance.stubs(:process_file_upload!).raises(SystemStackError)

        create_upload!("test/files/jpg/test.jpg", user: @user)

        assert_response 201
        assert_equal("Unexpected error while processing the file", Upload.last.error)
      end

      should "fail for a Flash file" do
        create_upload!("test/files/swf/compressed.swf", user: @user)

        assert_response 201
        assert_equal("Flash files are not supported", Upload.last.error)
      end

      context "for a file larger than the file size limit" do
        should "fail for a direct file upload" do
          stub_const(MediaAsset, :MAX_FILE_SIZE, 1.kilobyte) do
            create_upload!("test/files/jpg/test.jpg", user: @user)
          end

          assert_response 201
          assert_match("File size too large", Upload.last.error)
        end

        should "fail for a source upload with a Content-Length header" do
          stub_const(MediaAsset, :MAX_FILE_SIZE, 1.kilobyte) do
            create_upload!("https://httpbingo.org/bytes/2000", user: @user)
          end

          assert_response 201
          assert_match("File size too large", Upload.last.error)
        end

        should "fail for a source upload without a Content-Length header" do
          stub_const(MediaAsset, :MAX_FILE_SIZE, 1.kilobyte) do
            create_upload!("https://httpbingo.org/stream-bytes/2000", user: @user)
          end

          assert_response 201
          assert_match("File size too large", Upload.last.error)
        end
      end

      context "for an image that is too large" do
        should "fail before decoding the image" do
          MediaFile::Image.any_instance.stubs(:dimensions).returns([50_000, 50_000])
          MediaFile::Image.any_instance.expects(:is_corrupt?).never
          MediaFile::Image.any_instance.expects(:is_supported?).never

          create_upload!("test/files/png/test.png", user: @user)
          assert_match("Image resolution is too large", Upload.last.error)
        end
      end

      context "for a PNG that is too large to decode in memory" do
        should "fail before decoding the image" do
          MediaFile::Image.any_instance.stubs(:in_memory_size).returns(MediaAsset::MAX_IN_MEMORY_SIZE + 1)
          MediaFile::Image.any_instance.expects(:is_corrupt?).never
          MediaFile::Image.any_instance.expects(:pixel_hash).never

          create_upload!("test/files/png/test-interlaced.png", user: @user)
          assert_equal("Image is too large to decode", Upload.last.error)
        end
      end

      context "for a file with more metadata than exiftool can print" do
        should "fail" do
          stub_const(ExternalCommand, :OUTPUT_LIMIT, 100) do
            create_upload!("test/files/jpg/test.jpg", user: @user)
          end

          assert_match("File has too much metadata", Upload.last.error)
        end
      end

      context "for a file that makes a program call a blocked syscall" do
        should "log the upload, the uploader, and the file" do
          ExifTool.any_instance.stubs(:metadata).raises(ExternalCommand::SyscallError, "exiftool called a blocked syscall")
          Rails.logger.stubs(:error)
          Rails.logger.expects(:error).with do |message|
            message.match?(/\AUpload #\d+ by user ##{@user.id} \(#{@user.name}\) was blocked by the sandbox: exiftool called a blocked syscall/) &&
              message.include?("md5: ecef68c44edb8a0d6a3070b5f8e8ee76") && message.include?('source: "file://test.jpg"')
          end

          create_upload!("test/files/jpg/test.jpg", user: @user)
          assert_equal("File couldn't be processed", Upload.last.error)
        end

        should "save the file in the quarantine folder" do
          ExifTool.any_instance.stubs(:metadata).raises(ExternalCommand::SyscallError, "exiftool called a blocked syscall")
          create_upload!("test/files/jpg/test.jpg", user: @user)

          quarantined = Danbooru.config.storage_manager.open("/trash/quarantine/ecef68c44edb8a0d6a3070b5f8e8ee76.jpg")
          assert_equal(File.binread("test/files/jpg/test.jpg"), quarantined.read)
        end

        should "log, quarantine, and delete the stored files if it happens while generating previews" do
          MediaFile::Video.any_instance.stubs(:preview!).raises(ExternalCommand::SyscallError, "ffmpeg called a blocked syscall")
          Rails.logger.stubs(:error)
          Rails.logger.expects(:error).with { |message| message.start_with?("Upload #") && message.include?("was blocked by the sandbox") }

          create_upload!("test/files/mp4/test-300x300-av1.mp4", user: @user)
          media_asset = MediaAsset.last

          assert_equal("failed", media_asset.status)
          assert(media_asset.variants.none? { File.exist?(File.join(Danbooru.config.storage_manager.base_dir, it.file_path)) })
          assert_nothing_raised { Danbooru.config.storage_manager.open("/trash/quarantine/#{media_asset.md5}.mp4") }
        end

        should "not let a file name inside an archive add lines to the log" do
          ExifTool.any_instance.stubs(:metadata).raises(ExternalCommand::SyscallError, "exiftool called a blocked syscall")
          Rails.logger.stubs(:error)
          Rails.logger.expects(:error).with { |message| message.start_with?("Upload #") && message.exclude?("\n") && message.include?('"file://test.zip/test.jpg\nUpload #1') }

          Danbooru::Tempfile.create(["test-", ".zip"]) do |tempfile|
            Zip::OutputStream.open(tempfile.path) do |zip|
              zip.put_next_entry("test.jpg\nUpload #1 by user #1 (admin) was blocked by the sandbox")
              zip.write(File.binread("test/files/jpg/test.jpg"))
            end

            file = Rack::Test::UploadedFile.new(tempfile.path, original_filename: "test.zip")
            perform_enqueued_jobs do
              post_auth uploads_path(format: :json), @user, params: { upload: { files: { "0" => file }}}
            end
          end
        end
      end

      context "for a video that fails after its files are stored for a reason other than the sandbox" do
        should "keep the stored files and log the original error" do
          MediaMetadata.stubs(:new).raises(FFmpeg::Error, "ffprobe failed")
          Rails.logger.stubs(:error)
          Rails.logger.expects(:error).with { |message| message.include?("ffprobe failed") }

          create_upload!("test/files/mp4/test-300x300-av1.mp4", user: @user)
          media_asset = MediaAsset.last

          assert_equal("failed", media_asset.status)
          assert_equal("Video couldn't be processed", Upload.last.error)
          assert(media_asset.variants.all? { File.exist?(File.join(Danbooru.config.storage_manager.base_dir, it.file_path)) })
        end
      end

      context "for an image that is too narrow" do
        should "fail" do
          MediaFile::Image.any_instance.stubs(:dimensions).returns([9, 100])
          create_upload!("test/files/jpg/test.jpg", user: @user)

          assert_equal("error", Upload.last.status)
          assert_equal("File dimensions are too small (size: 9x100; min size: 10x10)", Upload.last.error)
          assert_equal(0, MediaAsset.count)
        end
      end

      context "for an image that is too short" do
        should "fail" do
          MediaFile::Image.any_instance.stubs(:dimensions).returns([100, 9])
          create_upload!("test/files/jpg/test.jpg", user: @user)

          assert_equal("error", Upload.last.status)
          assert_equal("File dimensions are too small (size: 100x9; min size: 10x10)", Upload.last.error)
          assert_equal(0, MediaAsset.count)
        end
      end

      context "for a video that is too small" do
        should "fail" do
          MediaFile::Video.any_instance.stubs(:dimensions).returns([9, 9])
          create_upload!("test/files/mp4/test-300x300-av1.mp4", user: @user)

          assert_equal("error", Upload.last.status)
          assert_equal("File dimensions are too small (size: 9x9; min size: 10x10)", Upload.last.error)
          assert_equal(0, MediaAsset.count)
        end
      end

      context "for a file that fails with a very long error message" do
        should "mark the upload as failed" do
          MediaFile::Image.any_instance.stubs(:dimensions).raises(MediaAsset::Error, SecureRandom.alphanumeric(20_000))
          create_upload!("test/files/jpg/test.jpg", user: @user)

          assert_equal("error", Upload.last.status)
          assert_equal("failed", UploadMediaAsset.last.status)
          assert_equal(2000, Upload.last.error.bytesize)
          assert_equal(10_000, UploadMediaAsset.last.error.bytesize)
        end
      end

      context "for a file whose dimensions can't be read" do
        should "fail" do
          MediaFile::Image.any_instance.stubs(:dimensions).returns([0, 0])
          create_upload!("test/files/jpg/test.jpg", user: @user)

          assert_equal("error", Upload.last.status)
          assert_equal("Couldn't read the file's dimensions", Upload.last.error)
          assert_equal(0, MediaAsset.count)
        end
      end

      context "for a video with too many frames" do
        should "fail before reading the frames" do
          FFmpeg.any_instance.stubs(:packet_count).returns(FFmpeg::MAX_PACKET_COUNT + 1)
          FFmpeg.any_instance.expects(:metadata).never

          create_upload!("test/files/mp4/test-300x300-vp9.mp4", user: @user)
          assert_match("Video has too many frames", Upload.last.error)
        end
      end

      context "for a corrupted file" do
        should "fail for a corrupted jpeg" do
          create_upload!("test/files/jpg/test-corrupt.jpg", user: @user)
          assert_match("corrupt", Upload.last.error)
        end

        should "fail for a corrupted gif" do
          create_upload!("test/files/gif/test-corrupt.gif", user: @user)
          assert_match("corrupt", Upload.last.error)
        end

        # https://schaik.com/pngsuite/pngsuite_xxx_png.html
        should "fail for a corrupted png" do
          create_upload!("test/files/png/test-corrupt.png", user: @user)
          assert_match("corrupt", Upload.last.error)
        end

        should "fail for a corrupted mp4" do
          create_upload!("test/files/mp4/test-corrupt.mp4", user: @user)
          assert_match("corrupt", Upload.last.error)
        end

        should "fail for an animated WebP that was cut off partway through" do
          webp = File.binread("test/files/webp/nyancat.webp")
          with_media_file(webp.byteslice(0, webp.bytesize / 2)) { |file| create_upload!(file.path, user: create(:user)) }

          assert_match("File is corrupt", Upload.last.error)
        end
      end

      context "for an unsupported AVIF file" do
        should "fail for a grid image" do
          create_upload!("test/files/avif/Image grid example.avif", user: @user)
          assert_match("File type is not supported", Upload.last.error)
        end

        should "fail for a grid image whose grid is item 1" do
          create_upload!("test/files/avif/grid-primary-item-1.avif", user: @user)
          assert_match("File type is not supported", Upload.last.error)
        end

        should "fail for a cropped image" do
          create_upload!("test/files/avif/kimono.crop.avif", user: @user)
          assert_match("File type is not supported", Upload.last.error)
        end

        should "fail for a rotated image" do
          create_upload!("test/files/avif/kimono.rotate90.avif", user: @user)
          assert_match("File type is not supported", Upload.last.error)
        end

        should "fail for an image sequence" do
          create_upload!("test/files/avif/sequence-with-pitm.avif", user: @user)
          assert_match("File type is not supported", Upload.last.error)
        end

        should "fail for a still image with an auxiliary image sequence" do
          create_upload!("test/files/avif/sequence-with-pitm-avif-major.avif", user: @user)
          assert_match("File type is not supported", Upload.last.error)
        end
      end

      context "for an unsupported video file" do
        should "fail for a .mkv file" do
          create_upload!("test/files/mkv/test-512x512.mkv", user: @user)
          assert_match("File type is not supported", Upload.last.error)
        end

        should "fail for a 10-bit color .mp4 file encoded with av1" do
          create_upload!("test/files/mp4/test-yuv420p10le-av1.mp4", user: @user)
          assert_match("File type is not supported", Upload.last.error)
        end

        should "fail for a 10-bit color .mp4 file encoded with h264" do
          create_upload!("test/files/mp4/test-yuv420p10le-h264.mp4", user: @user)
          assert_match("File type is not supported", Upload.last.error)
        end

        should "fail for a 10-bit color .mp4 file encoded with vp9" do
          create_upload!("test/files/mp4/test-yuv420p10le-vp9.mp4", user: @user)
          assert_match("File type is not supported", Upload.last.error)
        end

        should "fail for a 4:4:4 subsampled .mp4 file" do
          create_upload!("test/files/mp4/test-300x300-yuv444p-h264.mp4", user: @user)
          assert_match("File type is not supported", Upload.last.error)
        end

        should "fail for a 10-bit color .webm file encoded with vp9" do
          create_upload!("test/files/webm/test-yuv420p10le-vp9.webm", user: @user)
          assert_match("File type is not supported", Upload.last.error)
        end
      end

      context "for a video longer than the video length limit" do
        should "fail for a regular user" do
          stub_const(MediaAsset, :MAX_VIDEO_DURATION, 1) do
            create_upload!("test/files/mp4/test-300x300.mp4", user: @user)
          end

          assert_response 201
          assert_equal("error", Upload.last.status)
          assert_equal("File duration must be less than 1 seconds", Upload.last.error)
        end

        should "work for an admin" do
          stub_const(MediaAsset, :MAX_VIDEO_DURATION, 1) do
            create_upload!("test/files/mp4/test-300x300.mp4", user: create(:admin_user))
          end

          assert_response 201
          assert_equal("completed", Upload.last.status)
        end
      end

      context "for a video with a fake duration in the container metadata" do
        should "fail for a .webm file" do
          create_upload!("test/files/webm/test-16x16-fake-duration.webm", user: @user)

          assert_response 201
          assert_match("File duration must be less than", Upload.last.error)
        end

        should "fail for a .mp4 file" do
          create_upload!("test/files/mp4/test-16x16-fake-duration.mp4", user: @user)

          assert_response 201
          assert_match("File duration must be less than", Upload.last.error)
        end

        should "fail for a .webm file with a single long frame" do
          create_upload!("test/files/webm/test-16x16-one-frame-fake-duration.webm", user: @user)

          assert_response 201
          assert_match("File duration must be less than", Upload.last.error)
        end
      end

      context "for an unsupported archive type" do
        should "fail for a .tar file" do
          create_upload!("test/files/archive/ugoira.tar", user: @user)
          assert_match("File is not an image or video", Upload.last.error)
        end

        should "fail for a .tar.gz file" do
          create_upload!("test/files/archive/ugoira.tar.gz", user: @user)
          assert_match("File is not an image or video", Upload.last.error)
        end

        should "fail for an archive containing more than 100 files" do
          create_upload!("test/files/archive/bomb-10k-files.7z", user: @user)
          assert_response 422
          assert_match("'bomb-10k-files.7z' contains too many files (max 100 files per upload)", response.parsed_body.dig("errors", "base", 0))
        end

        should "fail for a decompression bomb" do
          create_upload!("test/files/archive/bomb-1-1G.rar", user: @user)
          assert_response 422
          assert_match("'bomb-1-1G.rar' is too large (uncompressed size: 1000 MB; max size: 100 MB)", response.parsed_body.dig("errors", "base", 0))
        end

        should "fail for an archive containing absolute paths" do
          create_upload!("test/files/archive/absolute-path.7z", user: @user)
          assert_response 422
          assert_match("'/tmp/foo/foo.txt' in 'absolute-path.7z' can't start with '/'", response.parsed_body.dig("errors", "base", 0))
        end

        should "fail for an archive containing '..' paths" do
          create_upload!("test/files/archive/zip-slip.zip", user: @user)
          assert_response 422
          assert_match(/'.*' in 'zip-slip\.zip' can't contain '\.\.' components/, response.parsed_body.dig("errors", "base", 0))
        end

        should "fail for an archive containing a path that's too long" do
          Danbooru::Tempfile.create(["danbooru-archive-", ".zip"]) do |file|
            Zip::File.open(file.path, create: true) { |zip| zip.add("#{"#{"a" * 200}/" * 6}test.jpg", "test/files/jpg/test.jpg") }
            create_upload!(file.path, user: @user)

            assert_response 422
            assert_match("'#{File.basename(file.path)}' contains a path that's too long (max 1024 bytes)", response.parsed_body.dig("errors", "base", 0))
          end
        end

        should "fail for a corrupt archive" do
          Danbooru::Tempfile.create(["danbooru-archive-", ".7z"]) do |file|
            File.binwrite(file.path, File.binread("test/files/archive/ugoira.7z").byteslice(0, 2000))
            create_upload!(file.path, user: @user)

            assert_response 422
            assert_equal(["'#{File.basename(file.path)}' couldn't be read (invalid or corrupt archive)"], response.parsed_body.dig("errors", "base"))
          end
        end

        should "fail for an encrypted archive" do
          # encrypted.zip and encrypted-headers.7z were created with `7z a -pSECRET` (and `-tzip`, or `-mhe=on` to encrypt
          # the file list too).
          %w[encrypted.zip encrypted-headers.7z].each do |name|
            create_upload!("test/files/archive/#{name}", user: @user)

            assert_response 422
            assert_equal(["'#{name}' couldn't be read (encrypted archives aren't supported)"], response.parsed_body.dig("errors", "base"))
          end
        end

        should "name the archive if it fails to extract after being validated" do
          create_upload!("test/files/archive/lzma2-4gb-dictionary.7z", user: @user)

          assert_response 201
          assert_equal("error", Upload.last.status)
          assert_equal("'lzma2-4gb-dictionary.7z' couldn't be extracted (invalid or corrupt archive)", Upload.last.error)
        end

        should "fail for an archive containing hardlinks" do
          create_upload!("test/files/archive/hardlink.rar", user: @user)
          assert_response 422
          assert_match("'b.jpg' in 'hardlink.rar' isn't a regular file", response.parsed_body.dig("errors", "base", 0))
        end

        should "fail for an archive containing symlinks" do
          create_upload!("test/files/archive/symlink.zip", user: @user)
          assert_response 422
          assert_match("'passwd' in 'symlink.zip' isn't a regular file", response.parsed_body.dig("errors", "base", 0))
        end
      end

      context "when re-uploading a media asset stuck in the 'processing' state" do
        should "mark the asset as failed" do
          MediaAsset.stubs(:sleep)
          asset = create(:media_asset, file: File.open("test/files/jpg/test.jpg"), status: "processing")
          create_upload!("test/files/jpg/test.jpg", user: @user)

          upload = Upload.last
          assert_match("Timed out while waiting for file to be processed", upload.reload.error)
          assert_equal("failed", asset.reload.status)
        end
      end

      context "for a source that doesn't contain any images" do
        should "fail" do
          create_upload!("https://yande.re/post/show/999999999", user: @user)

          assert_response 201
          assert_equal(true, Upload.last.is_errored?)
          assert_match("doesn't contain any images", Upload.last.error)
        end
      end

      context "for a source with too many images" do
        should "fail" do
          Source::Extractor::Null.any_instance.stubs(:response).returns(nil)
          Source::Extractor::Null.any_instance.stubs(:image_urls).returns(%w[https://example.com/1.jpg https://example.com/2.jpg https://example.com/3.jpg])

          stub_const(Upload, :MAX_IMAGES_PER_SOURCE_UPLOAD, 2) do
            create_upload!("https://example.com/post", user: @user)
          end

          assert_response 201
          assert_equal(true, Upload.last.is_errored?)
          assert_equal("https://example.com/post has too many images (images: 3; max: 2)", Upload.last.error)
          assert_equal(0, Upload.last.upload_media_assets.count)
        end
      end

      context "for a source that would put the user over the queued images limit" do
        should "fail" do
          create(:upload_media_asset, upload: create(:upload, uploader: @user), status: "pending")
          Source::Extractor::Null.any_instance.stubs(:response).returns(nil)
          Source::Extractor::Null.any_instance.stubs(:image_urls).returns(%w[https://example.com/1.jpg https://example.com/2.jpg])

          stub_const(Upload, :MAX_QUEUED_ASSETS, 2) do
            create_upload!("https://example.com/post", user: @user)
          end

          assert_response 201
          assert_equal(true, Upload.last.is_errored?)
          assert_equal("You have too many images queued for upload (queued: 1; new: 2; limit: 2). Try again later.", Upload.last.error)
          assert_equal(0, Upload.last.upload_media_assets.count)
        end
      end

      context "for a source that would put the user at the queued images limit" do
        should "queue the images" do
          create(:upload_media_asset, upload: create(:upload, uploader: @user), status: "pending")
          Source::Extractor::Null.any_instance.stubs(:response).returns(nil)
          Source::Extractor::Null.any_instance.stubs(:image_urls).returns(%w[https://cdn.donmai.us/original/d3/4e/d34e4cf0a437a5d65f8e82b7bcd02606.jpg https://cdn.donmai.us/original/8d/81/8d819da4871c3ca39f428999df8220ce.jpg])

          stub_const(Upload, :MAX_QUEUED_ASSETS, 3) do
            create_upload!("https://example.com/post", user: @user)
          end

          assert_response 201
          assert_nil(Upload.last.error)
          assert_equal(2, Upload.last.upload_media_assets.count)
        end
      end

      should "work for a source URL containing unicode characters" do
        source = "https://cdn.donmai.us/original/d3/4e/d34e4cf0a437a5d65f8e82b7bcd02606.jpg?one=東方&two=a%20b"

        upload = assert_successful_upload(source, user: @user)
        assert_equal(source, upload.source)
      end

      should "not normalize source URLs to NFC form" do
        # ブ = U+30D5 U+3099 ('KATAKANA LETTER HU', 'COMBINING KATAKANA-HIRAGANA VOICED SOUND MARK')
        source = "https://bond-live.com/en/wp-content/uploads/2024/12/Vライバー-アイキャッチ-23.png"

        upload = assert_successful_upload(source, user: @user)
        assert_equal(source, upload.source)
        assert_equal(source, upload.upload_media_assets.last.source_url)
      end

      context "with the autotagger enabled" do
        setup do
          Danbooru.config.stubs(:autotagger_url).returns("http://localhost:5000")
        end

        should "save the AI tags" do
          stub_request(:post, "http://localhost:5000/evaluate").to_return_json(body: [{ filename: "test.jpg", tags: { "1girl": 0.5 }}])
          upload = assert_successful_upload("test/files/jpg/test.jpg")

          assert_equal(1, upload.media_assets.first.ai_tags.count)
        end

        should "create AI tags if they don't exist" do
          assert_equal(false, Tag.exists?(name: "new_tag"))
          assert_equal(false, Tag.exists?(name: "rating:g"))

          stub_request(:post, "http://localhost:5000/evaluate").to_return_json(body: [{ filename: "test.jpg", tags: { "new_tag": 0.542, "rating:g": 0.249 }}])
          upload = assert_successful_upload("test/files/jpg/test.jpg")
          asset = upload.media_assets.first

          assert_equal(2, asset.ai_tags.count)
          assert_equal(true, Tag.exists?(name: "new_tag"))
          assert_equal(true, Tag.exists?(name: "rating:g"))
          assert_equal([["new_tag", 54], ["rating:g", 25]], asset.ai_tags.map { |ai| [ai.tag.name, ai.score] }.sort)
        end

        should "fail the upload if the autotagger isn't functioning" do
          stub_request(:post, "http://localhost:5000/evaluate").to_return(status: 500)
          create_upload!("test/files/jpg/test.jpg", user: @user)

          assert_response 201
          assert_match("Autotagger failed", Upload.last.error)
        end
      end

      should "save the EXIF metadata and the Danbooru commit that read it" do
        commit_hash = "0123456789abcdef0123456789abcdef01234567"
        commit_date = Time.utc(2026, 12, 4, 12, 34, 56)
        Rails.application.config.x.stubs(:git_hash).returns(commit_hash)
        Rails.application.config.x.stubs(:git_date).returns(commit_date)
        upload = assert_successful_upload("test/files/jpg/test.jpg")

        media_metadata = upload.media_assets.first.media_metadata
        assert_equal("JPEG", media_metadata.metadata["File:FileType"])
        assert_equal(commit_hash, media_metadata.commit_hash)
        assert_equal(commit_date, media_metadata.committed_at)
        assert_nil(media_metadata.metadata["Danbooru:Commit"])
        assert_nil(media_metadata.metadata["Danbooru:CommitDate"])
      end

      context "uploading an AVIF file" do
        should "generate thumbnails" do
          upload = assert_successful_upload("test/files/avif/paris_icc_exif_xmp.avif", user: @user)
          media_asset = upload.media_assets.first

          full_variant = media_asset.variant(:full).open_file
          assert_equal([403, 302], full_variant.dimensions)
          assert_equal(:jpg, full_variant.file_ext)

          assert_nil(media_asset.variant(:sample))
        end
      end

      context "uploading a WebP file" do
        should "generate thumbnails" do
          upload = assert_successful_upload("test/files/webp/fjord.webp", user: @user)
          media_asset = upload.media_assets.first

          full_variant = media_asset.variant(:full).open_file
          assert_equal([550, 368], full_variant.dimensions)
          assert_equal(:jpg, full_variant.file_ext)

          assert_nil(media_asset.variant(:sample))
        end

        should "not generate a full variant for an animated WebP" do
          upload = assert_successful_upload("test/files/webp/nyancat.webp", user: @user)
          media_asset = upload.media_assets.first

          assert_nil(media_asset.variant(:full))
        end
      end

      context "uploading a file from your computer" do
        should_upload_successfully("test/files/jpg/test.jpg")
        should_upload_successfully("test/files/png/test.png")
        should_upload_successfully("test/files/gif/test-static-32x32.gif")
        should_upload_successfully("test/files/gif/test-animated-86x52.gif")
        should_upload_successfully("test/files/mp4/test-300x300.mp4")
        should_upload_successfully("test/files/mp4/test-300x300-vp9.mp4")
        should_upload_successfully("test/files/mp4/test-300x300-yuvj420p-h264.mp4")
        should_upload_successfully("test/files/mp4/test-300x300-iso4.mp4")
        should_upload_successfully("test/files/mp4/test-300x300-h265.mp4")
        should_upload_successfully("test/files/mp4/test-300x300-av1.mp4")
        should_upload_successfully("test/files/mp4/test-audio.mp4")
        should_upload_successfully("test/files/mp4/test-audio.m4v")
        should_upload_successfully("test/files/mp4/test-iso5.mp4")
        should_upload_successfully("test/files/webm/test-512x512.webm")
        should_upload_successfully("test/files/webm/test-gbrp-vp9.webm")

        should_upload_successfully("test/files/avif/fox.profile0.8bpc.yuv420.monochrome.avif")
        should_upload_successfully("test/files/avif/hdr_cosmos01000_cicp9-16-9_yuv420_limited_qp40.avif")
        should_upload_successfully("test/files/avif/hdr_cosmos01000_cicp9-16-9_yuv444_full_qp40.avif")
        should_upload_successfully("test/files/avif/paris_icc_exif_xmp.avif")
        should_upload_successfully("test/files/avif/tiger_3layer_1res.avif")

        should_upload_successfully("test/files/webp/test.webp")
        should_upload_successfully("test/files/webp/fjord.webp")
        should_upload_successfully("test/files/webp/2_webp_a.webp")
        should_upload_successfully("test/files/webp/2_webp_ll.webp")
        should_upload_successfully("test/files/webp/Exif2.webp")
        should_upload_successfully("test/files/webp/lossless1.webp")
        should_upload_successfully("test/files/webp/lossy_alpha1.webp")
        should_upload_successfully("test/files/webp/nyancat.webp")
      end

      context "uploading a .zip file from your computer" do
        should "extract the files in order" do
          upload = assert_successful_upload("test/files/ugoira/ugoira.zip", user: @user)

          assert_equal(5, upload.media_asset_count)
          assert_equal(5, upload.upload_media_assets.size)
          assert_equal(5.times.map { |n| "file://ugoira.zip/00000#{n}.jpg" }, upload.upload_media_assets.order(:id).map(&:source_url))
        end

        should "upload the files in filename order" do
          upload = assert_successful_upload("test/files/archive/out-of-order.zip", user: @user)

          assert_equal(6, upload.media_asset_count)
          assert_equal(6, upload.upload_media_assets.size)
          assert_equal("file://out-of-order.zip/9/9.gif", upload.upload_media_assets[0].source_url)
          assert_equal("file://out-of-order.zip/9/10.gif", upload.upload_media_assets[1].source_url)
          assert_equal("file://out-of-order.zip/9/11.gif", upload.upload_media_assets[2].source_url)
          assert_equal("file://out-of-order.zip/10/9.gif", upload.upload_media_assets[3].source_url)
          assert_equal("file://out-of-order.zip/10/10.gif", upload.upload_media_assets[4].source_url)
          assert_equal("file://out-of-order.zip/10/11.gif", upload.upload_media_assets[5].source_url)
        end

        should "work for multiple archives and images at once" do
          files = %w[test/files/archive/directory.zip test/files/archive/ugoira.7z test/files/archive/ugoira.rar test/files/jpg/test.jpg]
          perform_enqueued_jobs do
            post_auth uploads_path(format: :json), @user, params: { upload: { files: files.each_with_index.to_h { |path, i| [i.to_s, Rack::Test::UploadedFile.new(path)] }}}
          end

          assert_response 201
          upload = Upload.last
          assert_equal("completed", upload.status)
          assert_equal(13, upload.upload_media_assets.size)
          assert_equal(%w[file://directory.zip/subdir/test.png file://directory.zip/test.png], upload.upload_media_assets.map(&:source_url).grep(/directory\.zip/))
          assert_equal(5, upload.upload_media_assets.map(&:source_url).grep(%r{\Afile://ugoira\.7z/}).size)
          assert_equal(5, upload.upload_media_assets.map(&:source_url).grep(%r{\Afile://ugoira\.rar/}).size)
        end

        should "not read the archives if the user has too many queued uploads" do
          create(:upload_media_asset, upload: create(:upload, uploader: @user), status: "pending")

          stub_const(Upload, :MAX_QUEUED_ASSETS, 0) do
            Danbooru::Tempfile.create(["danbooru-archive-", ".7z"]) do |corrupt|
              File.binwrite(corrupt.path, File.binread("test/files/archive/ugoira.7z").byteslice(0, 2000))
              post_auth uploads_path(format: :json), @user, params: { upload: { files: { "0" => Rack::Test::UploadedFile.new(corrupt.path) }}}

              assert_response 422
              assert_equal(["You have too many images queued for upload (queued: 1; limit: 0). Try again later."], response.parsed_body.dig("errors", "base"))
            end
          end
        end

        should "log and quarantine the archives if bin/archive calls a blocked syscall while reading them" do
          Danbooru::Archive.stubs(:run!).raises(ExternalCommand::SyscallError, "ruby called a blocked syscall")
          Rails.logger.stubs(:error)
          Rails.logger.expects(:error).with do |message|
            message.match?(/\AUpload by user ##{@user.id} \(#{@user.name}\) was blocked by the sandbox: ruby called a blocked syscall/) &&
              message.include?("md5: 017ef6a8d5397de06ea9f1245bdc554e") && message.include?('source: "file://directory.zip"')
          end

          create_upload!("test/files/archive/directory.zip", user: @user)

          assert_response 422
          assert_equal(["'directory.zip' couldn't be read (invalid or corrupt archive)"], response.parsed_body.dig("errors", "base"))
          quarantined = Danbooru.config.storage_manager.open("/trash/quarantine/017ef6a8d5397de06ea9f1245bdc554e.zip")
          assert_equal(File.binread("test/files/archive/directory.zip"), quarantined.read)
        end

        should "log and quarantine the archives if bin/archive calls a blocked syscall while extracting them" do
          Danbooru::Archive.any_instance.stubs(:extract_to!).raises(ExternalCommand::SyscallError, "ruby called a blocked syscall")
          Rails.logger.stubs(:error)
          Rails.logger.expects(:error).with do |message|
            message.match?(/\AUpload #\d+ by user ##{@user.id} \(#{@user.name}\) was blocked by the sandbox: ruby called a blocked syscall/) &&
              message.include?("md5: 017ef6a8d5397de06ea9f1245bdc554e") && message.include?('source: "file://directory.zip"')
          end

          create_upload!("test/files/archive/directory.zip", user: @user)

          assert_response 201
          assert_equal("error", Upload.last.status)
          assert_equal("'directory.zip' couldn't be extracted (invalid or corrupt archive)", Upload.last.error)
          quarantined = Danbooru.config.storage_manager.open("/trash/quarantine/017ef6a8d5397de06ea9f1245bdc554e.zip")
          assert_equal(File.binread("test/files/archive/directory.zip"), quarantined.read)
        end

        should "fail if the archives together are too large" do
          stub_const(MediaAsset, :MAX_FILE_SIZE, 10_000) do
            files = { "0" => Rack::Test::UploadedFile.new("test/files/ugoira/ugoira.zip"), "1" => Rack::Test::UploadedFile.new("test/files/archive/ugoira.7z") }
            post_auth uploads_path(format: :json), @user, params: { upload: { files: }}

            assert_response 422
            assert_equal(["The archives are too large (uncompressed size: 12 KB; max size: 9.77 KB)"], response.parsed_body.dig("errors", "base"))
          end
        end

        should "count the files in archives towards the file limit" do
          files = { "0" => Rack::Test::UploadedFile.new("test/files/archive/directory.zip"), "1" => Rack::Test::UploadedFile.new("test/files/jpg/test.jpg") }

          stub_const(Upload, :MAX_FILES_PER_UPLOAD, 2) do
            post_auth uploads_path(format: :json), @user, params: { upload: { files: files }}
            assert_response 422
            assert_equal(["Can't upload more than 2 files at a time (total: 3)"], response.parsed_body.dig("errors", "base"))
          end

          stub_const(Upload, :MAX_FILES_PER_UPLOAD, 3) do
            post_auth uploads_path(format: :json), @user, params: { upload: { files: files }}
            assert_response 201
          end
        end

        should "report which archive is invalid when uploading multiple archives" do
          Danbooru::Tempfile.create(["danbooru-archive-", ".7z"]) do |corrupt|
            File.binwrite(corrupt.path, File.binread("test/files/archive/ugoira.7z").byteslice(0, 2000))
            files = { "0" => Rack::Test::UploadedFile.new("test/files/archive/directory.zip"), "1" => Rack::Test::UploadedFile.new(corrupt.path), "2" => Rack::Test::UploadedFile.new("test/files/archive/symlink.zip") }
            post_auth uploads_path(format: :json), @user, params: { upload: { files: }}

            assert_response 422
            errors = response.parsed_body.dig("errors", "base")
            assert_equal(2, errors.size)
            assert_equal("'#{File.basename(corrupt.path)}' couldn't be read (invalid or corrupt archive)", errors[0])
            assert_match("'passwd' in 'symlink.zip' isn't a regular file", errors[1])
          end
        end

        should "keep files with non-ASCII names separate" do
          Danbooru::Tempfile.create(["danbooru-archive-", ".zip"]) do |file|
            Zip::File.open(file.path, create: true) do |zip|
              zip.add("あ.jpg", "test/files/jpg/test.jpg")
              zip.add("い.png", "test/files/png/test.png")
            end

            upload = assert_successful_upload(file.path, user: @user)
            name = File.basename(file.path)

            assert_equal(["file://#{name}/あ.jpg", "file://#{name}/い.png"], upload.upload_media_assets.map(&:source_url))
            assert_equal(2, upload.media_assets.map(&:md5).uniq.size)
          end
        end

        should "decode Shift_JIS file names" do
          Danbooru::Tempfile.create(["danbooru-archive-", ".zip"]) do |file|
            # Zips made on Japanese Windows store names in Shift_JIS without the UTF-8 flag.
            Zip::OutputStream.open(file.path) do |zip|
              %w[画像２.jpg 画像１０.png 画像１.gif].zip(%w[jpg/test.jpg png/test.png gif/test.gif]).each do |entry_name, path|
                zip.put_next_entry(entry_name.encode("Shift_JIS").b)
                zip.write(File.binread("test/files/#{path}"))
              end
            end

            upload = assert_successful_upload(file.path, user: @user)
            name = File.basename(file.path)

            assert_equal(%W[file://#{name}/画像１.gif file://#{name}/画像１０.png file://#{name}/画像２.jpg], upload.upload_media_assets.map(&:source_url))
            assert_equal(3, upload.media_assets.map(&:md5).uniq.size)
          end
        end

        should "not count directories toward the file limit" do
          Danbooru::Tempfile.create(["danbooru-archive-", ".zip"]) do |file|
            Zip::OutputStream.open(file.path) do |zip|
              20.times { |n| zip.put_next_entry("dir#{n}/") }
              zip.put_next_entry("dir0/test.jpg")
              zip.write(File.binread("test/files/jpg/test.jpg"))
            end

            stub_const(Upload, :MAX_FILES_PER_UPLOAD, 10) do
              upload = assert_successful_upload(file.path, user: @user)
              assert_equal(["file://#{File.basename(file.path)}/dir0/test.jpg"], upload.upload_media_assets.map(&:source_url))
            end
          end
        end

        should "ignore macOS and Windows metadata files" do
          Danbooru::Tempfile.create(["danbooru-archive-", ".zip"]) do |file|
            Zip::OutputStream.open(file.path) do |zip|
              { "a.jpg" => File.binread("test/files/jpg/test.jpg"), "__MACOSX/._a.jpg" => "\x00\x05\x16\x07", "__MACOSX/sub/._b.jpg" => "x", "sub/.DS_Store" => "Bud1", "Thumbs.db" => "x", "desktop.ini" => "x" }.each do |name, data|
                zip.put_next_entry(name)
                zip.write(data)
              end
            end

            upload = assert_successful_upload(file.path, user: @user)
            assert_equal(["file://#{File.basename(file.path)}/a.jpg"], upload.upload_media_assets.map(&:source_url))
          end
        end

        should "fail for an archive without any files" do
          Danbooru::Tempfile.create(["danbooru-archive-", ".zip"]) do |file|
            Zip::OutputStream.open(file.path) do |zip|
              zip.put_next_entry("dir/")
              zip.put_next_entry("__MACOSX/._a.jpg")
              zip.write("x")
            end
            create_upload!(file.path, user: @user)

            assert_response 422
            assert_equal(["'#{File.basename(file.path)}' doesn't contain any files"], response.parsed_body.dig("errors", "base"))
          end
        end

        should "work for a .zip file containing directories" do
          upload = assert_successful_upload("test/files/archive/directory.zip", user: @user)

          assert_equal(2, upload.media_asset_count)
          assert_equal(2, upload.upload_media_assets.size)
          assert_equal("file://directory.zip/subdir/test.png", upload.upload_media_assets[0].source_url)
          assert_equal("file://directory.zip/test.png", upload.upload_media_assets[1].source_url)
        end

        should "keep the images in an archive that also has other files" do
          Danbooru::Tempfile.create(["danbooru-archive-", ".zip"]) do |file|
            Zip::File.open(file.path, create: true) do |zip|
              zip.add("readme.txt", "test/files/jpg/README.md")
              zip.add("10.jpg", "test/files/jpg/test.jpg")
              zip.add("2.png", "test/files/png/test.png")
            end
            create_upload!(file.path, user: @user)
          end

          upload = Upload.last
          assert_response 201
          assert_equal(["completed", 3], [upload.status, upload.media_asset_count])
          assert_equal(%w[2.png 10.jpg readme.txt], upload.upload_media_assets.map { File.basename(it.source_url) })
          assert_equal(%w[active active failed], upload.upload_media_assets.map(&:status))
          assert_equal([nil, nil, "File is not an image or video"], upload.upload_media_assets.map(&:error))
        end
      end

      context "uploading a ugoira file from your computer" do
        should "fail without extracting a ugoira with compressed files" do
          create_upload!("test/files/ugoira/ugoira-compressed.zip", user: @user)

          assert_response 201
          assert_equal("ugoira must not be compressed", Upload.last.error)
        end

        should "fail with a readable error for a ugoira with a null byte in a file name" do
          Danbooru::Tempfile.create(["danbooru-ugoira-", ".zip"]) do |file|
            write_raw_zip(file, [
              { name: "animation.json", data: [{ file: "000000.jpg", delay: 100 }].to_json },
              { name: "000000\0.jpg", data: File.binread("test/files/jpg/test.jpg") },
            ])

            create_upload!(file.path, user: @user)

            assert_response 201
            assert_equal("error", Upload.last.status)
            assert_equal("file '000000?.jpg' has invalid name (expected '000000.jpg')", Upload.last.error)
          end
        end

        should "work for a ugoira in gallery-dl format" do
          upload = assert_successful_upload("test/files/ugoira/ugoira-95239241-gallery-dl.zip", user: @user)
          media_asset = upload.media_assets.first
          metadata = media_asset.metadata

          assert_equal(1, upload.media_asset_count)
          assert_equal(1, upload.upload_media_assets.size)
          assert_equal("file://ugoira-95239241-gallery-dl.zip", upload.upload_media_assets.first.source_url)
          assert_equal("zip", media_asset.file_ext)
          assert_equal("7fe767b4e202415a2b2dec2a82be3b69", media_asset.md5)
          assert_equal([170] * 10, metadata["Ugoira:FrameDelays"])
        end

        should "work for a ugoira in PixivUtil2 format" do
          upload = assert_successful_upload("test/files/ugoira/ugoira-95239241-pixivutil2.zip", user: @user)
          media_asset = upload.media_assets.first
          metadata = media_asset.metadata

          assert_equal(1, upload.media_asset_count)
          assert_equal(1, upload.upload_media_assets.size)
          assert_equal("file://ugoira-95239241-pixivutil2.zip", upload.upload_media_assets.first.source_url)
          assert_equal("zip", media_asset.file_ext)
          assert_equal("dbfe1d5764eb24f3d55224f85ef3383c", media_asset.md5)
          assert_equal([170] * 10, metadata["Ugoira:FrameDelays"])
        end

        should "work for a ugoira in PixivToolkit format" do
          upload = assert_successful_upload("test/files/ugoira/ugoira-95239241-pixivtoolkit.zip", user: @user)
          media_asset = upload.media_assets.first
          metadata = media_asset.metadata

          assert_equal(1, upload.media_asset_count)
          assert_equal(1, upload.upload_media_assets.size)
          assert_equal("file://ugoira-95239241-pixivtoolkit.zip", upload.upload_media_assets.first.source_url)
          assert_equal("zip", media_asset.file_ext)
          assert_equal("8d03702cc61e625b03cca3d556a163a1", media_asset.md5)
          assert_equal([170] * 10, metadata["Ugoira:FrameDelays"])
        end

        should "say that the file is corrupt if animation.json is empty" do
          Dir.mktmpdir do |dir|
            File.write("#{dir}/animation.json", "")
            Danbooru::Archive.run!(
              "create-ugoira", "#{dir}/ugoira.zip", "2024-10-17T03:31:43",
              "000000.jpg", Rails.root.join("test/files/jpg/test.jpg").to_s,
              "000001.jpg", Rails.root.join("test/files/jpg/test.jpg").to_s,
              "animation.json", "#{dir}/animation.json",
              read: [Rails.root.join("test/files/jpg/test.jpg").to_s, "#{dir}/animation.json"], write: [dir],
            )

            create_upload!("#{dir}/ugoira.zip", user: @user)
            assert_response 201
            assert_equal(["File is corrupt"], Upload.last.upload_media_assets.map(&:error))
          end
        end

        should "say that the file is corrupt if it only contains animation.json" do
          Dir.mktmpdir do |dir|
            File.write("#{dir}/animation.json", "[]")
            Danbooru::Archive.run!("create-ugoira", "#{dir}/ugoira.zip", "2024-10-17T03:31:43", "animation.json", "#{dir}/animation.json", read: ["#{dir}/animation.json"], write: [dir])

            create_upload!("#{dir}/ugoira.zip", user: @user)
            assert_response 201
            assert_equal(["File is corrupt"], Upload.last.upload_media_assets.map(&:error))
          end
        end
      end

      context "uploading a .rar file from your computer" do
        should "extract the files" do
          upload = assert_successful_upload("test/files/archive/ugoira.rar", user: @user)

          assert_equal(5, upload.media_asset_count)
          assert_equal(5, upload.upload_media_assets.size)
          assert_equal("file://ugoira.rar/000000.jpg", upload.upload_media_assets[0].source_url)
        end
      end

      context "uploading a .7z file from your computer" do
        should "extract the files" do
          upload = assert_successful_upload("test/files/archive/ugoira.7z", user: @user)

          assert_equal(5, upload.media_asset_count)
          assert_equal(5, upload.upload_media_assets.size)
          assert_equal("file://ugoira.7z/000000.jpg", upload.upload_media_assets[0].source_url)
        end
      end

      context "uploading multiple files from your computer" do
        should "upload every file" do
          files = {
            "0" => Rack::Test::UploadedFile.new("test/files/jpg/test.jpg"),
            "1" => Rack::Test::UploadedFile.new("test/files/png/test.png"),
            "2" => Rack::Test::UploadedFile.new("test/files/gif/test.gif"),
          }

          post_auth uploads_path(format: :json), @user, params: { upload: { files: files }}

          upload = Upload.last
          assert_response 201
          assert_equal("", upload.error.to_s)
          assert_equal("completed", upload.status)
          assert_equal(3, upload.media_asset_count)
        end
      end

      context "uploading a ugoira from a source" do
        should "work for a ugoira from Pixiv" do
          upload = assert_successful_upload("https://www.pixiv.net/en/artworks/45982180", user: @user)

          assert_equal([60] * 70, upload.media_assets.first.metadata["Ugoira:FrameDelays"])
          assert_equal(:webm, upload.media_assets.first.variant(:sample).open_file.file_ext)
        end

        should "work for a ugoira from another site" do
          upload = assert_successful_upload("https://files.catbox.moe/e60b4y.zip", user: @user)
          media_asset = upload.media_assets.first
          metadata = media_asset.metadata

          assert_equal(1, upload.media_asset_count)
          assert_equal(1, upload.upload_media_assets.size)
          assert_equal("https://files.catbox.moe/e60b4y.zip", upload.upload_media_assets.first.source_url)
          assert_equal("zip", media_asset.file_ext)
          assert_equal("7fe767b4e202415a2b2dec2a82be3b69", media_asset.md5)
          assert_equal([170] * 10, metadata["Ugoira:FrameDelays"])
        end
      end

      context "uploading a .zip file from a source" do
        should "not work" do
          create_upload!("https://files.catbox.moe/afau3v.zip", user: @user)

          assert_response 201
          assert_equal(true, Upload.last.is_errored?)
          assert_equal("File is not an image or video", Upload.last.error)
        end
      end

      context "uploading a webpage from an unsupported site" do
        should "fail with an unsupported site error" do
          create_upload!("https://example.com", user: @user)

          assert_response 201
          assert_equal(true, Upload.last.is_errored?)
          assert_equal("example.com is not a supported site. Try using the direct image URL instead", Upload.last.error)
        end
      end

      context "uploading a file from a source" do
        should_upload_successfully("https://yande.re/post/show/482880")
        should_upload_successfully("https://panchokworkshop.com/520") # Tistory blog on a custom domain
        should_upload_successfully("https://bsky.app/profile/mzmanjo.bsky.social/post/3l7sbtazthn23")
      end

      should "rate limit uploads by level and upload history" do
        source = "https://cdn.donmai.us/original/d3/4e/d34e4cf0a437a5d65f8e82b7bcd02606.jpg"

        post_auth uploads_path(format: :json), create(:builder_user), params: { upload: { source: source }}
        assert_rate_limit("uploads:create", per_minute: 24, burst: 60)

        post_auth uploads_path(format: :json), @user, params: { upload: { source: source }}
        assert_rate_limit("uploads:create", per_minute: 1, burst: 10)

        create(:completed_source_upload, uploader: @user)
        travel(5.hours)
        post_auth uploads_path(format: :json), @user, params: { upload: { source: source }}
        assert_rate_limit("uploads:create", per_minute: 2, burst: 15)

        post = create(:deleted_post, uploader: @user)
        travel(5.hours)
        post_auth uploads_path(format: :json), @user, params: { upload: { source: source }}
        assert_rate_limit("uploads:create", per_minute: 4, burst: 30)

        post.update!(is_deleted: false)
        post_auth uploads_path(format: :json), @user, params: { upload: { source: source }}
        assert_rate_limit("uploads:create", per_minute: 8, burst: 60)
      end

      should "rate limit invalid uploads separately" do
        post_auth uploads_path(format: :json), @user
        assert_rate_limit("uploads:create:invalid", per_minute: 60, burst: 1)
      end

      should "let the same file be uploaded and posted again after its post is expunged" do
        admin = create(:admin_user)
        post = create(:post_with_file, uploader: @user, filename: "jpg/test.jpg")
        post_auth expunge_moderator_post_post_path(post), admin, params: { format: "js" }
        perform_enqueued_jobs
        assert_equal("deleted", post.media_asset.reload.status)

        file = Rack::Test::UploadedFile.new("test/files/jpg/test.jpg")
        post_auth uploads_path(format: :json), @user, params: { upload: { files: { "0" => file }}}
        perform_enqueued_jobs

        upload = @user.uploads.last
        assert_equal("completed", upload.status)
        assert_equal("active", upload.media_assets.sole.status)
        assert_equal(post.md5, upload.media_assets.sole.md5)
        assert_not_equal(post.media_asset, upload.media_assets.sole)

        post_auth posts_path, @user, params: { upload_media_asset_id: upload.upload_media_assets.sole.id, post: { tag_string: "reuploaded", rating: "g" }}
        assert_redirected_to Post.last
        assert_equal(upload.media_assets.sole, Post.last.media_asset)
      end

      should "return an error for a file param that isn't a file" do
        assert_no_difference("Upload.count") do
          post_auth uploads_path(format: :json), @user, params: { upload: { files: { "0" => "x" }}}
        end

        assert_response 422
        assert_equal({ "files" => ["must be a file"] }, response.parsed_body["errors"])
      end

      should "work when the same new file is given twice" do
        files = {
          "0" => Rack::Test::UploadedFile.new("test/files/jpg/test.jpg"),
          "1" => Rack::Test::UploadedFile.new("test/files/jpg/test.jpg"),
        }

        assert_difference("MediaAsset.count", 1) do
          post_auth uploads_path(format: :json), @user, params: { upload: { files: files }}
        end

        assert_response 201
        upload = Upload.last
        assert_equal(["completed", nil, 2], [upload.status, upload.error, upload.media_asset_count])
        assert_equal(%w[active active], upload.upload_media_assets.map(&:status))
        assert_equal([MediaAsset.last.id] * 2, upload.upload_media_assets.map(&:media_asset_id))
      end
    end
  end
end
