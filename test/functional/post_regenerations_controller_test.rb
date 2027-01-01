require "test_helper"

class PostRegenerationsControllerTest < ActionDispatch::IntegrationTest
  context "The post regenerations controller" do
    setup do
      @mod = create(:moderator_user, created_at: 1.month.ago)
      @post = create(:post_with_file)
      perform_enqueued_jobs # add post to iqdb
    end

    context "create action" do
      should "return 400 for a post_id param that isn't a string or integer" do
        post_auth post_regenerations_path, @mod, params: { post_id: [@post.id], category: "iqdb" }, as: :json
        assert_response 400
        assert_no_enqueued_jobs(only: RegeneratePostJob)
      end

      should "return 400 for a category param that isn't a single value" do
        post_auth post_regenerations_path, @mod, params: { post_id: @post.id, category: ["iqdb"] }
        assert_response 400

        post_auth post_regenerations_path, @mod, params: { post_id: @post.id, category: { a: "iqdb" }}
        assert_response 400

        post_auth "/post_regenerations?post_id=#{@post.id}&category[]", @mod
        assert_response 400

        assert_no_enqueued_jobs(only: RegeneratePostJob)
      end

      should "regenerate the post in a background job" do
        post_auth post_regenerations_path, @mod, params: { post_id: @post.id, category: "iqdb" }

        assert_redirected_to @post
        assert_enqueued_jobs(1, only: RegeneratePostJob)
      end

      should "not allow non-mods to regenerate posts" do
        post_auth post_regenerations_path, create(:user), params: { post_id: @post.id, category: "iqdb" }
        assert_response 403
      end

      context "for an IQDB regeneration" do
        should "add the post to IQDB again" do
          Danbooru.config.stubs(:iqdb_url).returns("http://localhost:5588")
          request = stub_request(:post, "http://localhost:5588/images/#{@post.id}").to_return_json(body: {})

          post_auth post_regenerations_path, @mod, params: { post_id: @post.id, category: "iqdb" }
          perform_enqueued_jobs(only: RegeneratePostJob)
          perform_enqueued_jobs(only: IqdbAddPostJob)

          assert_redirected_to @post
          assert_requested(request)
        end

        should "log a mod action" do
          post_auth post_regenerations_path, @mod, params: { post_id: @post.id, category: "iqdb" }
          perform_enqueued_jobs

          assert_equal(@mod, ModAction.last.creator)
          assert_equal("post_regenerate_iqdb", ModAction.last.category)
          assert_equal("regenerated IQDB for post ##{@post.id}", ModAction.last.description)
          assert_equal(@post, ModAction.last.subject)
          assert_equal(@mod, ModAction.last.creator)
        end
      end

      context "for an image sample regeneration" do
        should "regenerate missing thumbnails" do
          @preview_file_size = @post.media_asset.variant(:"180x180").open_file.size
          @post.media_asset.variant(:"180x180").delete_file!
          assert_raise(Errno::ENOENT) { @post.file(:"180x180") }

          post_auth post_regenerations_path, @mod, params: { post_id: @post.id }
          perform_enqueued_jobs

          assert_equal(@preview_file_size, @post.file(:"180x180").size)
        end

        should "log a mod action" do
          post_auth post_regenerations_path, @mod, params: { post_id: @post.id }
          perform_enqueued_jobs

          assert_equal(@mod, ModAction.last.creator)
          assert_equal("post_regenerate", ModAction.last.category)
          assert_equal("regenerated image samples for post ##{@post.id}", ModAction.last.description)
          assert_equal(@post, ModAction.last.subject)
          assert_equal(@mod, ModAction.last.creator)
        end

        should "fix the width and height of exif-rotated images" do
          @post = create(:post_with_file, filename: "jpg/test-rotation-90cw.jpg")

          post_auth post_regenerations_path, @mod, params: { post_id: @post.id }
          perform_enqueued_jobs
          @post.reload

          assert_equal(96, @post.image_width)
          assert_equal(128, @post.image_height)
          assert_equal(96, @post.media_asset.image_width)
          assert_equal(128, @post.media_asset.image_height)
        end

        should "fix large animated PNGs that were incorrectly detected as static" do
          stub_const(MediaAsset, :LARGE_IMAGE_WIDTH, 500) do
            @post = create(:post_with_file, filename: "apng/ezgif-apng.png")
            @post.media_asset.update!(duration: nil)
            @post.update!(tag_string: "animated")
            assert_equal(true, MediaAsset.find(@post.media_asset.id).has_variant?(:sample))

            post_auth post_regenerations_path, @mod, params: { post_id: @post.id }
            perform_enqueued_jobs
            @post.reload

            assert_equal(true, @post.media_asset.is_animated_png?)
            assert_equal(false, @post.media_asset.has_variant?(:sample))
            assert_equal(true, @post.has_tag?("animated_png"))
          end
        end

        should "replace the AI tags" do
          Danbooru.config.stubs(:autotagger_url).returns("http://localhost:5000")
          stub_request(:post, "http://localhost:5000/evaluate").to_return_json(body: [{ filename: "test.jpg", tags: { "1girl": 0.6, "solo": 0.6 }}])

          post_auth post_regenerations_path, @mod, params: { post_id: @post.id }
          perform_enqueued_jobs(only: RegeneratePostJob)
          assert_equal([["1girl", 60], ["solo", 60]], AITag.where(media_asset_id: @post.media_asset.id).map { |ai_tag| [ai_tag.tag.name, ai_tag.score] }.sort)

          stub_request(:post, "http://localhost:5000/evaluate").to_return_json(body: [{ filename: "test.jpg", tags: { solo: 0.7, smile: 0.7 }}])
          post_auth post_regenerations_path, @mod, params: { post_id: @post.id }
          perform_enqueued_jobs(only: RegeneratePostJob)
          assert_equal([["smile", 70], ["solo", 70]], AITag.where(media_asset_id: @post.media_asset.id).map { |ai_tag| [ai_tag.tag.name, ai_tag.score] }.sort)
        end
      end
    end
  end
end
