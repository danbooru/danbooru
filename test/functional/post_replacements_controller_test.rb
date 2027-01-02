require "test_helper"

class PostReplacementsControllerTest < ActionDispatch::IntegrationTest
  context "The post replacements controller" do
    context "create action" do
      context "replacing a post with a file that makes a program call a blocked syscall" do
        should "fail, log the replacement, quarantine the file, and delete its stored files" do
          @post = create(:post)
          user = create(:moderator_user)
          md5 = Digest::MD5.file("test/files/mp4/test-300x300-av1.mp4").hexdigest
          MediaFile::Video.any_instance.stubs(:preview!).raises(ExternalCommand::SyscallError, "ffmpeg called a blocked syscall")
          Rails.logger.stubs(:error)
          Rails.logger.expects(:error).with { |message| message.start_with?("Replacement of post ##{@post.id} by user ##{user.id} (#{user.name}) was blocked by the sandbox: ffmpeg called a blocked syscall") }

          file = Rack::Test::UploadedFile.new(Rails.root.join("test/files/mp4/test-300x300-av1.mp4"))
          post_auth post_replacements_path(format: :json), user, params: { post_id: @post.id, post_replacement: { replacement_file: file }}

          assert_response 422
          assert_equal(["File couldn't be processed"], response.parsed_body.dig("errors", "base"))
          assert_not_equal(md5, @post.reload.md5)
          stored_files = Dir.glob("#{Danbooru.config.storage_manager.base_dir}/**/*#{md5}*").map { it.delete_prefix(Danbooru.config.storage_manager.base_dir.to_s) }
          assert_equal(["/trash/quarantine/#{md5}.mp4"], stored_files)
        end
      end

      context "replacing a post when an unexpected error happens" do
        should "show a generic error and log the error" do
          @post = create(:post, file_size: 789)
          MediaFile::Image.any_instance.stubs(:preview!).raises(NoMethodError, "undefined method 'secret_internal_detail'")
          DanbooruLogger.expects(:log).with { |error, **params| error.is_a?(NoMethodError) && params == { expected: false, post_id: @post.id } }

          file = Rack::Test::UploadedFile.new("test/files/jpg/test.jpg")
          assert_no_difference("PostReplacement.count") do
            post_auth post_replacements_path(format: :json), create(:moderator_user), params: { post_id: @post.id, post_replacement: { replacement_file: file }}
          end

          assert_response 422
          assert_equal(["Unexpected error while processing the file"], response.parsed_body.dig("errors", "base"))
          assert_equal(789, @post.reload.file_size)
        end
      end

      context "replacing a post from a source url" do
        should "replace the post" do
          assert_difference("PostReplacement.count") do
            @post = create(:post, tag_string: "image_sample")

            post_auth post_replacements_path, create(:moderator_user), params: {
              post_id: @post.id,
              post_replacement: {
                replacement_url: "https://cdn.donmai.us/original/d3/4e/d34e4cf0a437a5d65f8e82b7bcd02606.jpg",
                tags: "replaced -image_sample",
              },
            }

            assert_redirected_to @post
            assert_equal("Post replaced", flash[:notice])
          end

          @replacement = PostReplacement.last
          assert_equal(459, @replacement.image_width)
          assert_equal(650, @replacement.image_height)
          assert_equal(127_238, @replacement.file_size)
          assert_equal("jpg", @replacement.file_ext)
          assert_equal("d34e4cf0a437a5d65f8e82b7bcd02606", @replacement.md5)

          assert_equal(@post.image_width, @replacement.old_image_width)
          assert_equal(@post.image_height, @replacement.old_image_height)
          assert_equal(@post.file_size, @replacement.old_file_size)
          assert_equal(@post.file_ext, @replacement.old_file_ext)
          assert_equal(@post.md5, @replacement.old_md5)
          assert_equal(@post.tag_string, "image_sample")

          @post.reload
          assert_equal("d34e4cf0a437a5d65f8e82b7bcd02606", @post.md5)
          assert_equal("d34e4cf0a437a5d65f8e82b7bcd02606", @post.media_asset.variant(:original).open_file.md5)
          assert_equal("https://cdn.donmai.us/original/d3/4e/d34e4cf0a437a5d65f8e82b7bcd02606.jpg", @post.source)
          assert_equal(459, @post.image_width)
          assert_equal(650, @post.image_height)
          assert_equal(127_238, @post.file_size)
          assert_equal("jpg", @post.file_ext)
          assert_equal("replaced", @post.tag_string)
        end
      end

      context "replacing a post with the same file" do
        should "only change the source to the final source" do
          @post = create(:post)

          post_auth post_replacements_path, create(:moderator_user), params: {
            post_id: @post.id,
            post_replacement: {
              replacement_file: Rack::Test::UploadedFile.new("test/files/png/test.png"),
              final_source: "blah",
            },
          }

          assert_redirected_to @post
          assert_equal("Post replaced", flash[:notice])
          assert_equal("blah", @post.reload.source)
        end
      end

      context "replacing a post with an image that is too small" do
        should "fail" do
          @post = create(:post, file_size: 789)
          file = Rack::Test::UploadedFile.new("test/files/jpg/test.jpg")
          MediaFile::Image.any_instance.stubs(:dimensions).returns([9, 9])

          assert_no_difference("PostReplacement.count") do
            post_auth post_replacements_path(format: :json), create(:moderator_user), params: { post_id: @post.id, post_replacement: { replacement_file: file }}
          end

          assert_response 422
          assert_equal(["File dimensions are too small (size: 9x9; min size: 10x10)"], response.parsed_body.dig("errors", "base"))
          assert_equal(789, @post.reload.file_size)
        end
      end

      context "replacing a post with a file with an invalid filename" do
        should "fail if the filename isn't valid UTF-8" do
          @post = create(:post, file_size: 789)
          file = Rack::Test::UploadedFile.new("test/files/jpg/test.jpg", original_filename: "a\xFF.jpg".b)

          assert_no_difference("PostReplacement.count") do
            post_auth post_replacements_path(format: :json), create(:moderator_user), params: { post_id: @post.id, post_replacement: { replacement_file: file }}
          end

          assert_response 422
          assert_equal(["'a�.jpg' isn't a valid filename (filenames must be UTF-8)"], response.parsed_body.dig("errors", "base"))
          assert_equal(789, @post.reload.file_size)
        end

        should "show the error on the post page after redirecting" do
          @post = create(:post, file_size: 789)
          file = Rack::Test::UploadedFile.new("test/files/jpg/test.jpg", original_filename: "a\xFF.jpg".b)

          post_auth post_replacements_path, create(:moderator_user), params: { post_id: @post.id, post_replacement: { replacement_file: file }}
          assert_redirected_to post_path(@post)

          follow_redirect!
          assert_select "#notice", text: /isn't a valid filename/
        end

        should "fail if the filename contains a NUL byte" do
          @post = create(:post, file_size: 789)
          body = "--xyz\r\nContent-Disposition: form-data; name=\"post_replacement[replacement_file]\"; filename=\"a%00b.jpg\"\r\nContent-Type: image/jpeg\r\n\r\n".b + File.binread("test/files/jpg/test.jpg") + "\r\n--xyz--\r\n".b

          assert_no_difference("PostReplacement.count") do
            post_auth post_replacements_path(post_id: @post.id, format: :json), create(:moderator_user), headers: { "Content-Type": "multipart/form-data; boundary=xyz" }, params: body
          end

          assert_response 422
          assert_equal(["'a�b.jpg' isn't a valid filename (filenames can't contain control characters)"], response.parsed_body.dig("errors", "base"))
          assert_equal(789, @post.reload.file_size)
        end

        should "succeed if the filename has non-ASCII characters" do
          @post = create(:post)
          file = Rack::Test::UploadedFile.new("test/files/jpg/test.jpg", original_filename: "あ.jpg")

          assert_difference("PostReplacement.count", 1) do
            post_auth post_replacements_path, create(:moderator_user), params: { post_id: @post.id, post_replacement: { replacement_file: file }}
          end

          assert_redirected_to @post
          assert_equal("file://あ.jpg", PostReplacement.last.replacement_url)
        end
      end

      context "when a post with the same MD5 already exists" do
        should "return an error" do
          @post1 = create(:post, md5: "ecef68c44edb8a0d6a3070b5f8e8ee76", file_size: 1234)
          @post2 = create(:post, file_size: 789)

          post_auth post_replacements_path, create(:moderator_user), params: {
            post_id: @post2.id,
            post_replacement: {
              replacement_file: Rack::Test::UploadedFile.new("test/files/jpg/test.jpg"),
            },
          }

          assert_redirected_to @post2
          assert_equal("Duplicate of post ##{@post1.id}", flash[:notice])
          assert_equal(789, @post2.reload.file_size)
        end
      end

      context "replacing a post with a Pixiv page URL" do
        should "replace with the full size image" do
          skip "Pixiv credentials not configured" unless Source::Extractor::Pixiv.enabled?

          @post = create(:post)

          post_auth post_replacements_path, create(:moderator_user), params: {
            post_id: @post.id,
            post_replacement: {
              replacement_url: "https://www.pixiv.net/en/artworks/62247350",
            },
          }

          assert_redirected_to @post
          assert_equal("Post replaced", flash[:notice])

          assert_equal(80, @post.reload.image_width)
          assert_equal(82, @post.image_height)
          assert_equal(16_275, @post.file_size)
          assert_equal("png", @post.file_ext)
          assert_equal("4ceadc314938bc27f3574053a3e1459a", @post.md5)
          assert_equal("4ceadc314938bc27f3574053a3e1459a", Digest::MD5.file(@post.file).hexdigest)
          assert_equal("https://i.pximg.net/img-original/img/2017/04/04/08/54/15/62247350_p0.png", @post.replacements.last.replacement_url)
          assert_equal("https://i.pximg.net/img-original/img/2017/04/04/08/54/15/62247350_p0.png", @post.source)
        end
      end

      context "replacing a post with a blog post on a custom domain" do
        should "replace with the full size image" do
          @post = create(:post)

          stub_request(:get, "https://blog.kakaocdn.net/dn/S2xgM/btsdPLPqB9a/dE5Z7C9TuybOkAUOL0btf0/img.jpg").to_return(body: Rails.root.join("test/files/jpg/test.jpg").binread, headers: { "Content-Type": "image/jpeg" })

          post_auth post_replacements_path, create(:moderator_user), params: { post_id: @post.id, post_replacement: { replacement_url: "https://panchokworkshop.com/520" }}

          assert_redirected_to @post
          assert_equal("Post replaced", flash[:notice])
          assert_equal(28_086, @post.reload.file_size)
        end
      end

      context "replacing a post with a Pixiv ugoira" do
        should "save the frame data" do
          skip "Pixiv credentials not configured" unless Source::Extractor::Pixiv.enabled?

          @post = create(:post)
          post_auth post_replacements_path, create(:moderator_user), params: {
            post_id: @post.id,
            post_replacement: {
              replacement_url: "https://www.pixiv.net/en/artworks/62247364",
            },
          }

          assert_redirected_to @post
          assert_equal("Post replaced", flash[:notice])

          assert_equal(80, @post.reload.image_width)
          assert_equal(82, @post.image_height)
          assert_equal(33_197, @post.file_size)
          assert_equal("zip", @post.file_ext)
          assert_equal("87ddf73e2c6fccef8dd6870cdfc0f245", @post.md5)
          assert_equal("87ddf73e2c6fccef8dd6870cdfc0f245", @post.media_asset.variant(:original).open_file.md5)

          assert_equal("https://i.pximg.net/img-zip-ugoira/img/2017/04/04/08/57/38/62247364_ugoira1920x1080.zip?original", @post.source)
          assert_equal([125, 125], @post.media_asset.frame_delays)
        end
      end

      context "replacing a post with a danbooru media asset" do
        should "replace with the full size image" do
          # XXX Stub the https://danbooru.donmai.us/media_assets/:id response.
          image_url = "https://cdn.donmai.us/original/ec/ef/ecef68c44edb8a0d6a3070b5f8e8ee76.jpg"
          Source::Extractor::Danbooru2.any_instance.stubs(:api_response).returns({ media_asset: { variants: [{ type: "original", url: image_url }] }})
          Source::Extractor::Danbooru2.any_instance.stubs(:download_file!).with(image_url).returns(MediaFile.open("test/files/jpg/test.jpg"))

          @post = create(:post)

          post_auth post_replacements_path, create(:moderator_user), params: {
            post_id: @post.id,
            post_replacement: {
              replacement_url: "https://danbooru.donmai.us/media_assets/1",
            },
          }

          assert_redirected_to @post
          assert_equal("Post replaced", flash[:notice])
          assert_equal("ecef68c44edb8a0d6a3070b5f8e8ee76", @post.reload.md5)
          # XXX: this should really change the source to the media_asset instead.
          assert_equal(image_url, @post.replacements.last.replacement_url)
          assert_equal(image_url, @post.source)
        end
      end

      context "replacing a post containing notes" do
        should "rescale the notes" do
          as(create(:user)) do
            @post = create(:post, image_width: 1000, image_height: 670)
            @note = @post.notes.create!(x: 80, y: 82, width: 80, height: 82, body: "test", created_at: 1.day.ago)
          end

          post_auth post_replacements_path, create(:moderator_user), params: {
            post_id: @post.id,
            post_replacement: {
              replacement_file: Rack::Test::UploadedFile.new("test/files/jpg/test.jpg"),
            },
          }

          assert_redirected_to @post
          assert_equal("Post replaced", flash[:notice])
          assert_equal(Digest::MD5.file("test/files/jpg/test.jpg").hexdigest, @post.reload.md5)
          assert_equal([500, 335], [@post.image_width, @post.image_height])

          assert_equal([40, 41, 40, 41], [@note.reload.x, @note.y, @note.width, @note.height])
        end

        should "rescale notes at the edge of the image when the replacement is larger" do
          post = create(:post, image_width: 250, image_height: 167)
          note = as(create(:user)) { post.notes.create!(x: 200, y: 107, width: 50, height: 60, body: "test") }
          file = Rack::Test::UploadedFile.new("test/files/jpg/test.jpg")

          post_auth post_replacements_path, create(:moderator_user), params: { post_id: post.id, post_replacement: { replacement_file: file }}

          assert_equal("Post replaced", flash[:notice])
          assert_equal([500, 335], [post.reload.image_width, post.image_height])
          assert_equal([400, 215, 100, 120], [note.reload.x, note.y, note.width, note.height])
        end
      end

      context "a replacement without a file or URL" do
        should "return an error" do
          @post = create(:post)
          post_auth post_replacements_path, create(:moderator_user), params: { post_id: @post.id, post_replacement: { replacement_url: "" }}

          assert_redirected_to @post
          assert_match(/No file or source URL provided/, flash[:notice])
          assert_equal(0, PostReplacement.count)
        end
      end

      context "a replacement URL that contains multiple images" do
        should "return an error" do
          @post = create(:post)

          post_auth post_replacements_path, create(:moderator_user), params: {
            post_id: @post.id,
            post_replacement: {
              replacement_url: "https://bsky.app/profile/dylanmacri.bsky.social/post/3mqyyhlp6xc2i",
            },
          }

          assert_redirected_to @post
          assert_match(/has multiple images/, flash[:notice])
        end
      end

      context "a replacement URL that doesn't contain any images" do
        should "return an error" do
          @post = create(:post)

          post_auth post_replacements_path, create(:moderator_user), params: {
            post_id: @post.id,
            post_replacement: {
              replacement_url: "https://bsky.app/profile/ixy.bsky.social/post/3aaaaaaaaaaaa",
            },
          }

          assert_redirected_to @post
          assert_match(/has no images/, flash[:notice])
        end

        should "show an error when the replacement URL isn't a URL, like the source of a book" do
          post = create(:post, source: "Some Artist Book, page 27")

          assert_no_difference("PostReplacement.count") do
            post_auth post_replacements_path(format: :json), create(:moderator_user), params: { post_id: post.id, post_replacement: { replacement_url: "Some Artist Book, page 27" }}
          end

          assert_response 422
          assert_equal(["Some Artist Book, page 27 has no images"], response.parsed_body.dig("errors", "base"))
          assert_equal([post.md5, "Some Artist Book, page 27"], Post.where(id: post.id).pick(:md5, :source))
        end
      end

      context "a replacement that fails" do
        should "not create a post replacement record" do
          @post = create(:post)

          assert_no_difference("PostReplacement.count") do
            post_auth post_replacements_path, create(:moderator_user), params: {
              post_id: @post.id,
              post_replacement: {
                replacement_file: Rack::Test::UploadedFile.new("test/files/ugoira/animation.json"),
              },
            }

            assert_redirected_to @post
            assert_equal("File is not an image or video", flash[:notice])
          end
        end
      end

      should "show an error and leave the post unchanged when the final source is too long" do
        post = create(:post, source: "https://example.com/page/1")
        file = Rack::Test::UploadedFile.new("test/files/jpg/test.jpg")

        assert_no_difference("PostReplacement.count") do
          post_auth post_replacements_path(format: :json), create(:moderator_user), params: { post_id: post.id, post_replacement: { replacement_file: file, final_source: "https://example.com/#{"x" * 1300}" }}
        end

        assert_response 422
        assert_equal(["Source is too long (maximum is 1200 characters)"], response.parsed_body.dig("errors", "base"))
        assert_equal([post.md5, "https://example.com/page/1", 1500], Post.where(id: post.id).pick(:md5, :source, :image_width))
      end

      should "return 400 for a missing or malformed post" do
        user = create(:moderator_user)

        post_auth post_replacements_path(format: :json), user, params: { post_replacement: { replacement_url: "https://example.com/image.jpg" }}
        assert_response 400

        post_auth post_replacements_path(format: :json), user, params: { post_id: ["1"], post_replacement: { replacement_url: "https://example.com/image.jpg" }}
        assert_response 400
      end

      should "return 404 for a nonexistent post" do
        post_auth post_replacements_path(format: :json), create(:moderator_user), params: { post_id: 0, post_replacement: { replacement_url: "https://example.com/image.jpg" }}
        assert_response 404
      end

      should "not allow non-mods to replace posts" do
        assert_difference("PostReplacement.count", 0) do
          @post = create(:post)
          post_auth post_replacements_path(post_id: @post.id), create(:user), params: { post_replacement: { replacement_url: "https://cdn.donmai.us/original/d3/4e/d34e4cf0a437a5d65f8e82b7bcd02606.jpg" }}
          assert_response 403
        end
      end

      should "update the automatic tags to match the new file" do
        post = create(:post, tag_string: "touhou")
        user = create(:moderator_user)

        video = Rack::Test::UploadedFile.new("test/files/mp4/test-300x300.mp4")
        post_auth post_replacements_path, user, params: { post_id: post.id, post_replacement: { replacement_file: video, final_source: "https://example.com/1" }}
        assert_equal("Post replaced", flash[:notice])
        assert_equal("animated lowres touhou video", post.reload.tag_string)

        image = Rack::Test::UploadedFile.new("test/files/jpg/test.jpg")
        post_auth post_replacements_path, user, params: { post_id: post.id, post_replacement: { replacement_file: image, final_source: "https://example.com/1" }}
        assert_equal("Post replaced", flash[:notice])
        assert_equal("lowres touhou", post.reload.tag_string)
      end

      should "leave a flagged post flagged and in the modqueue" do
        post = create(:post)
        flag = create(:post_flag, post: post)
        user = create(:moderator_user)
        file = Rack::Test::UploadedFile.new("test/files/jpg/test.jpg")

        post_auth post_replacements_path, user, params: { post_id: post.id, post_replacement: { replacement_file: file }}
        assert_equal("Post replaced", flash[:notice])
        assert_equal("ecef68c44edb8a0d6a3070b5f8e8ee76", post.reload.md5)
        assert_equal([true, "pending"], [post.is_flagged?, flag.reload.status])

        get_auth modqueue_index_path(format: :json), user
        assert_response :success
        assert_equal([post.id], response.parsed_body.pluck("id"))
      end
    end

    context "new action" do
      should "render" do
        get_auth new_post_replacement_path, create(:moderator_user), params: { post_id: create(:post).id }

        assert_response :success
        assert_select "form input[type=file][name='post_replacement[replacement_file]']"
        assert_select "form input[name='post_replacement[replacement_url]']"
      end

      should "return 400 for a missing post" do
        get_auth new_post_replacement_path, create(:moderator_user)
        assert_response 400

        get_auth new_post_replacement_path(format: :json), create(:moderator_user)
        assert_response 400
      end

      should "return 404 for a nonexistent post" do
        get_auth new_post_replacement_path(post_id: 0, format: :json), create(:moderator_user)
        assert_response 404
      end
    end

    should "return 404 when a moderator tries to update a replacement" do
      replacement = create(:post_replacement)
      path = post_replacement_path(replacement, format: :json)
      params = { post_replacement: { file_size: 42 }}
      login_as(create(:moderator_user))

      put path, params: params
      assert_response 404

      patch path, params: params
      assert_response 404
    end

    context "index action" do
      setup do
        @admin = create(:admin_user)
        @mod = create(:moderator_user)

        @post_replacement = create(:post_replacement, creator: @mod, post: create(:post, tag_string: "touhou"))
        @admin_replacement = create(:post_replacement, creator: @admin)
      end

      should "list the replacements" do
        get post_replacements_path

        assert_response :success
        assert_select "tbody tr", count: 2
        assert_select "#post-replacement-#{@post_replacement.id} a[href='#{post_path(@post_replacement.post)}']"
      end

      should "only list the post's replacements on /posts/:id/replacements" do
        get "/posts/#{@post_replacement.post_id}/replacements.json"
        assert_response :success
        assert_equal([@post_replacement.id], response.parsed_body.pluck("id"))
      end

      should "return 400 for a post_id param that is an array or hash" do
        get "/post_replacements?post_id[]"
        assert_response 400

        get post_replacements_path(post_id: [@post_replacement.post_id])
        assert_response 400

        get post_replacements_path(post_id: { a: @post_replacement.post_id })
        assert_response 400
      end

      should "return 404 on /posts/:id/replacements if the ID isn't a whole number" do
        get "/posts/#{@post_replacement.post_id},#{@admin_replacement.post_id}/replacements.json"
        assert_response 404

        get "/posts/#{@post_replacement.post_id}abc/replacements"
        assert_response 404
      end

      should "only allow moderators to search for partial md5s" do
        get_auth post_replacements_path(search: { old_md5_like: "*" }), create(:user), as: :json
        assert_response 422

        get_auth post_replacements_path(search: { old_md5_like: "*" }), create(:moderator_user), as: :json
        assert_response :success
      end

      should respond_to_search.with { [@admin_replacement, @post_replacement] }
      should respond_to_search(post_tags_match: "touhou").with { @post_replacement }
      should respond_to_search(creator: { level: User::Levels::ADMIN }).with { @admin_replacement }
      should respond_to_search(creator_name: -> { @mod.name }).with { @post_replacement }

      context "for a replacement on a post the user can't see" do
        setup do
          @hidden_replacement = create(:post_replacement, creator: @mod)
          @hidden_replacement.post.update!(is_banned: true)
        end

        should "not show the md5s in the API" do
          get post_replacement_path(@hidden_replacement), as: :json

          assert_response :success
          assert_not(response.parsed_body.key?("md5"))
          assert_not(response.parsed_body.key?("old_md5"))
        end

        should "not show the md5s in the HTML" do
          get post_replacements_path(search: { id: @hidden_replacement.id })

          assert_response :success
          assert_no_match(@hidden_replacement.md5, response.body)
          assert_no_match(@hidden_replacement.old_md5, response.body)
        end

        should "not show the old media asset's image in the API" do
          get post_replacements_path(search: { post_id: @hidden_replacement.post_id }, only: "id,old_media_asset"), as: :json

          assert_response :success
          old_asset = response.parsed_body.first["old_media_asset"]
          assert_equal(@hidden_replacement.old_media_asset_id, old_asset["id"])
          assert_not(old_asset.key?("md5"))
          assert_not(old_asset.key?("file_key"))
          assert_not(old_asset.key?("variants"))
        end

        should "show the md5s to users who can see the post" do
          get_auth post_replacement_path(@hidden_replacement), create(:approver), as: :json

          assert_response :success
          assert_equal(@hidden_replacement.md5, response.parsed_body["md5"])
          assert_equal(@hidden_replacement.old_md5, response.parsed_body["old_md5"])
        end

        should "return an error for partial md5 searches by non-moderators" do
          get post_replacements_path(search: { md5_like: "0*" }), as: :json
          assert_response 422

          get post_replacements_path(search: { old_md5_regex: "^0" }), as: :json
          assert_response 422

          get post_replacements_path(search: { media_asset: { md5_like: "0*" }}), as: :json
          assert_response 422
        end

        should "allow exact md5 searches by non-moderators" do
          get post_replacements_path(search: { md5: @hidden_replacement.md5 }), as: :json

          assert_equal([@hidden_replacement.id], response.parsed_body.pluck("id"))
        end

        should "allow partial md5 searches by moderators" do
          get_auth post_replacements_path(search: { md5_like: "#{@hidden_replacement.md5.first(4)}*" }), @mod, as: :json

          assert_equal([@hidden_replacement.id], response.parsed_body.pluck("id"))
        end
      end

      should "shorten long sources that are links" do
        replacement = create(:post_replacement, post: create(:post, source: "https://example.com/#{"a" * 200}.jpg"), replacement_url: "https://example.com/#{"b" * 200}.jpg")

        get post_replacements_path
        assert_response :success
        assert_equal(["https://example.com/#{"a" * 41}...", "https://example.com/#{"b" * 41}..."], css_select("#post-replacement-#{replacement.id} .source-column dd a").map(&:text))
      end
    end

    context "show action" do
      setup do
        @replacement = create(:post_replacement)
      end

      should "render for html" do
        get post_replacement_path(@replacement)

        assert_redirected_to post_replacements_path(search: { id: @replacement.id })
      end

      should "render for json" do
        get post_replacement_path(@replacement), as: :json

        assert_response :success
        assert_equal(@replacement.id, response.parsed_body["id"])
        assert_equal(@replacement.post_id, response.parsed_body["post_id"])
      end
    end
  end
end
