require "test_helper"

class ArtistCommentariesControllerTest < ActionDispatch::IntegrationTest
  context "The artist commentaries controller" do
    setup do
      @user = create(:user, created_at: 2.weeks.ago)
      as(@user) do
        @commentary = create(:artist_commentary, post: build(:post, tag_string: "hakurei_reimu", uploader: @user), original_title: "ot1", translated_title: "tt1")
        @other_commentary = create(:artist_commentary, translated_title: "", translated_description: "")
      end
    end

    context "index action" do
      setup do
        @deleted_commentary = create(:artist_commentary, original_title: "", original_description: "", translated_title: "", translated_description: "")
      end

      should "return 422 for true/false params that aren't true or false" do
        get artist_commentaries_path, params: { search: { is_deleted: "abc" }}, as: :json
        assert_response 422
        assert_equal("is_deleted must be true or false", response.parsed_body["message"])

        get artist_commentaries_path, params: { search: { original_present: "abc" }}, as: :json
        assert_response 422

        get artist_commentaries_path, params: { search: { translated_present: "abc" }}, as: :json
        assert_response 422
      end

      should "list the commentaries" do
        get artist_commentaries_path

        assert_response :success
        assert_select "#artist-commentary-#{@commentary.id}", text: /ot1/
      end

      should_when_fixed "find text enclosed in angle brackets with search[text_matches] (#7262)" do
        commentary = create(:artist_commentary, original_title: "<Citrussian Moon>")
        get artist_commentaries_path, params: { search: { text_matches: "Citrussian" }}, as: :json

        assert_equal([commentary.id], response.parsed_body.pluck("id"))
      end

      should "return 422 for a text_matches param that isn't a string" do
        get artist_commentaries_path, params: { search: { text_matches: ["a", "b"] }}, as: :json
        assert_response 422
        assert_equal("text_matches must be a string", response.parsed_body["message"])

        get artist_commentaries_path, params: { search: { text_matches: { a: "b" }}}, as: :json
        assert_response 422
      end

      should "not return more than 200 commentaries per page in HTML, or 1000 in the API" do
        post = @commentary.post
        md5s = Array.new(200) { SecureRandom.hex(16) }
        media_asset_ids = MediaAsset.insert_all!(md5s.map { |md5| post.media_asset.attributes.except("id").merge("md5" => md5, "file_key" => MediaAsset.generate_file_key) }, returning: :id).pluck("id") # rubocop:disable Rails/SkipsModelValidations
        MediaMetadata.insert_all!(media_asset_ids.map { |id| { media_asset_id: id } }) # rubocop:disable Rails/SkipsModelValidations
        post_ids = Post.insert_all!(md5s.map { |md5| post.attributes.except("id").merge("md5" => md5) }, returning: :id).pluck("id") # rubocop:disable Rails/SkipsModelValidations
        ArtistCommentary.insert_all!(post_ids.map { |post_id| @commentary.attributes.except("id").merge("post_id" => post_id) }) # rubocop:disable Rails/SkipsModelValidations

        get artist_commentaries_path(limit: 1000), as: :json
        assert_response :success
        assert_operator(response.parsed_body.size, :>, 200)

        get artist_commentaries_path(limit: 1000)
        assert_response :success
        assert_select "tbody tr", count: 200
      end

      should respond_to_search.with { [@deleted_commentary, @other_commentary, @commentary] }
      should respond_to_search(text_matches: "ot1").with { @commentary }
      should "order commentaries by post" do
        @commentary.update!(post: create(:post))

        get artist_commentaries_path(search: { order: "post_id" }), as: :json
        assert_equal([@commentary.id, @deleted_commentary.id, @other_commentary.id], response.parsed_body.pluck("id"))

        get artist_commentaries_path(search: { order: "post_id_asc" }), as: :json
        assert_equal([@other_commentary.id, @deleted_commentary.id, @commentary.id], response.parsed_body.pluck("id"))
      end

      should "order commentaries by when they were updated" do
        @commentary.update!(updated_at: 1.hour.from_now)

        get artist_commentaries_path(search: { order: "updated_at" }), as: :json
        assert_equal([@commentary.id, @deleted_commentary.id, @other_commentary.id], response.parsed_body.pluck("id"))

        get artist_commentaries_path(search: { order: "updated_at_asc" }), as: :json
        assert_equal([@other_commentary.id, @deleted_commentary.id, @commentary.id], response.parsed_body.pluck("id"))
      end
      should respond_to_search(original_present: "true").with { [@other_commentary, @commentary] }
      should respond_to_search(translated_present: "true").with { @commentary }
      should respond_to_search(is_deleted: "yes").with { @deleted_commentary }
      should respond_to_search(order: "id_asc").with { [@commentary, @other_commentary, @deleted_commentary] }

      should respond_to_search(post_id: -> { @commentary.post_id }).with { @commentary }
      should respond_to_search(post_tags_match: "hakurei_reimu").with { @commentary }
      should respond_to_search(post: { uploader_name: -> { @user.name }}).with { @commentary }
    end

    context "show action" do
      should "render" do
        get artist_commentary_path(@commentary.id)
        assert_redirected_to(@commentary.post)

        get artist_commentary_path(post_id: @commentary.post_id)
        assert_redirected_to(@commentary.post)
      end

      should "return 404 for a post ID that isn't a whole number" do
        get post_artist_commentary_path("#{@commentary.post_id}abc")
        assert_response 404
      end

      should "return 400 for an id param that is an array or hash" do
        get post_artist_commentary_path(@commentary.post, id: [@commentary.id])
        assert_response 400

        get post_artist_commentary_path(@commentary.post, id: { a: @commentary.id })
        assert_response 400
      end
    end

    context "edit action" do
      should "render for html and js" do
        post = create(:post)
        get_auth edit_post_artist_commentary_path(post), @user
        assert_response :success

        get_auth edit_post_artist_commentary_path(post), @user, xhr: true, as: :js
        assert_response :success
        assert_includes response.body, "Danbooru.Dialog.open("
      end

      should "not allow anonymous, banned users, or banned posts" do
        post = create(:post)
        get edit_post_artist_commentary_path(post)
        assert_response 403

        get_auth edit_post_artist_commentary_path(post), create(:banned_user)
        assert_response 403

        get_auth edit_post_artist_commentary_path(create(:post, is_banned: true)), @user
        assert_response 403
      end

      should "select the post's current commentary tag" do
        get_auth edit_post_artist_commentary_path(create(:post, tag_string: "commentary untranslatable_commentary")), @user
        assert_response :success
        assert_select "#artist_commentary_commentary_tag_untranslatable_commentary[checked]"

        get_auth edit_post_artist_commentary_path(create(:post)), @user
        assert_response :success
        assert_select "#artist_commentary_commentary_tag_none[checked]"
      end

      should "return 404 for a nonexistent post and 406 for json" do
        get_auth edit_post_artist_commentary_path(0), @user
        assert_response 404

        get_auth edit_post_artist_commentary_path(create(:post)), @user, as: :json
        assert_response 406
      end
    end

    context "create_or_update action" do
      should "return 404 for a missing or nonexistent post" do
        put_auth create_or_update_artist_commentaries_path(format: :json), @user
        assert_response 404

        put_auth create_or_update_artist_commentaries_path(artist_commentary: { post_id: 0, original_title: "foo" }, format: :json), @user
        assert_response 404
      end

      should "return 400 for a post_id param that isn't a string or integer" do
        put_auth create_or_update_artist_commentaries_path, @user, params: { artist_commentary: { post_id: [create(:post).id], original_title: "foo" }}, as: :json
        assert_response 400

        put_auth create_or_update_artist_commentaries_path, @user, params: { post_id: { a: 1 }, artist_commentary: { original_title: "foo" }}, as: :json
        assert_response 400
      end

      should "render for create" do
        assert_difference("ArtistCommentary.count", 1) do
          put_auth create_or_update_artist_commentaries_path(artist_commentary: { original_title: "foo", post_id: create(:post).id }, format: "js"), @user, as: :js
        end
        assert_response :success
      end

      should "render for update" do
        put_auth create_or_update_artist_commentaries_path(artist_commentary: { post_id: @commentary.post_id, original_title: "foo" }, format: "js"), @user

        assert_response :success
        assert_equal("foo", @commentary.reload.original_title)
      end

      should "keep the fields that weren't sent" do
        put_auth create_or_update_post_artist_commentary_path(@commentary.post, format: :json), @user, params: { artist_commentary: { original_title: "new" }}, as: :json

        assert_response :success
        assert_equal("new", @commentary.reload.original_title)
        assert_equal("tt1", @commentary.translated_title)
      end

      should "leave the post's commentary tags alone when no commentary tags are given" do
        post = as(@user) { create(:post, tag_string: "aaaa commentary check_commentary") }
        put_auth create_or_update_post_artist_commentary_path(post, format: :json), @user, params: { artist_commentary: { original_title: "foo" }}

        assert_response :success
        assert_equal("foo", post.reload.artist_commentary.original_title)
        assert_equal(%w[aaaa check_commentary commentary], post.tag_array.sort)
      end

      should "save null fields as empty" do
        post = create(:post)
        put_auth create_or_update_post_artist_commentary_path(post, format: :json), @user, params: { artist_commentary: { original_title: "foo", original_description: nil, translated_title: nil, translated_description: nil }}, as: :json
        assert_response :success
        assert_equal(["foo", "", "", ""], post.reload.artist_commentary.values_at(:original_title, :original_description, :translated_title, :translated_description))

        put_auth create_or_update_post_artist_commentary_path(post, format: :json), @user, params: { artist_commentary: { original_title: nil }}, as: :json
        assert_response :success
        assert_equal("", post.reload.artist_commentary.original_title)

        get post_path(post)
        assert_response :success
      end

      should "show the form with the errors and the submitted values when the commentary is invalid" do
        put_auth create_or_update_post_artist_commentary_path(@commentary.post), @user, params: { artist_commentary: { original_title: "x" * 601, translated_description: "new description", commentary_tag: "check_commentary" }}

        assert_response :success
        assert_select "h1", text: "Edit Artist Commentary for Post ##{@commentary.post_id}"
        assert_select "#edit-commentary .notice-error", text: /Original title is too long/
        assert_select "#artist_commentary_original_title[value=?]", "x" * 601
        assert_select "#artist_commentary_translated_description", text: "new description"
        assert_select "#artist_commentary_commentary_tag_check_commentary[checked]"
        assert_equal("ot1", @commentary.reload.original_title)
      end

      should "keep a post edit saved after the post was loaded when adding a commentary tag" do
        post = as(@user) { create(:post, tag_string: "aaaa") }
        stale_post = Post.find(post.id)
        Post.stubs(:find).with(post.id.to_s).returns(stale_post)
        as(create(:user)) { post.update!(tag_string: "aaaa zzzz") }

        put_auth create_or_update_artist_commentaries_path(format: :json), @user, params: { artist_commentary: { post_id: post.id, original_title: "foo", commentary_tag: "commentary" }}

        assert_response :success
        assert_equal("aaaa commentary zzzz", post.reload.tag_string)
        assert_equal(1, Tag.find_by_name("zzzz").post_count)
      end

      should_when_fixed "not create an empty commentary (#4852)" do
        post = as(@user) { create(:post) }
        commentary_params = { post_id: post.id, original_title: "", original_description: "", translated_title: "", translated_description: "" }
        put_auth create_or_update_artist_commentaries_path(format: "js"), @user, params: { artist_commentary: commentary_params }

        assert_nil(post.reload.artist_commentary)
      end

      should "show an error and save nothing if the commentary tag can't be added to the post" do
        post = create(:post, tag_string: "aaaa")

        stub_const(Post, :MAX_TAG_COUNT, 1) do
          assert_no_difference(["ArtistCommentary.count", "ArtistCommentaryVersion.count"]) do
            put_auth create_or_update_artist_commentaries_path(format: "js"), @user, params: { artist_commentary: { post_id: post.id, original_title: "foo", commentary_tag: "commentary" }}
          end
        end

        assert_response :success
        assert_js_notice(:error, "Post cannot have more than 1 tags")
        assert_equal("aaaa", post.reload.tag_string)
      end

      should "save the commentary if the post can't be saved and the commentary tag wasn't changed" do
        post = create(:post, tag_string: "aaaa commentary")

        stub_const(Post, :MAX_TAG_COUNT, 1) do
          put_auth create_or_update_artist_commentaries_path(format: "js"), @user, params: { artist_commentary: { post_id: post.id, original_title: "foo", commentary_tag: "commentary" }}
        end

        assert_response :success
        assert_equal("location.reload();", response.body.strip)
        assert_equal("foo", post.reload.artist_commentary.original_title)
      end

      should "save the commentary if the post can't be saved and the preselected tag wasn't changed on a post with two commentary tags" do
        post = create(:post, tag_string: "aaaa commentary untranslatable_commentary")

        stub_const(Post, :MAX_TAG_COUNT, 1) do
          put_auth create_or_update_artist_commentaries_path(format: "js"), @user, params: { artist_commentary: { post_id: post.id, original_title: "foo", commentary_tag: "untranslatable_commentary" }}
        end

        assert_response :success
        assert_equal("location.reload();", response.body.strip)
        assert_equal("foo", post.reload.artist_commentary.original_title)
        assert_equal(%w[aaaa commentary untranslatable_commentary], post.tag_array.sort)
      end

      should "save the commentary if the post can't be saved and the preselected tag wasn't changed on a post with conflicting commentary tags" do
        post = create(:post, tag_string: "aaaa commentary commentary_request")

        stub_const(Post, :MAX_TAG_COUNT, 1) do
          put_auth create_or_update_artist_commentaries_path(format: "js"), @user, params: { artist_commentary: { post_id: post.id, original_title: "foo", commentary_tag: "commentary" }}
        end

        assert_response :success
        assert_equal("location.reload();", response.body.strip)
        assert_equal("foo", post.reload.artist_commentary.original_title)
        assert_equal("aaaa commentary commentary_request", post.tag_string)
      end

      should "return an error and save nothing for an unknown commentary tag" do
        put_auth create_or_update_post_artist_commentary_path(@commentary.post, format: :json), @user, params: { artist_commentary: { original_title: "new", commentary_tag: "foo" }}

        assert_response 422
        assert_match(/must be commentary, /, response.parsed_body.dig("errors", "commentary_tag", 0))
        assert_equal("ot1", @commentary.reload.original_title)
        assert_equal(false, @commentary.post.has_tag?("foo"))
      end

      should "show an error if the commentary is invalid" do
        put_auth create_or_update_artist_commentaries_path(format: "js"), @user, params: { artist_commentary: { post_id: @commentary.post_id, original_title: "x" * 601 }}

        assert_js_notice(:error, "Original title is too long (maximum is 600 characters)")
      end

      should "not create commentary on a banned post" do
        post = create(:post, is_banned: true)

        assert_no_difference("ArtistCommentary.count") do
          put_auth create_or_update_artist_commentaries_path(artist_commentary: { original_title: "foo", post_id: post.id }, format: "json"), @user
        end
        assert_response 403
      end

      should "not update commentary on a banned post" do
        @commentary.post.update!(is_banned: true)
        put_auth create_or_update_artist_commentaries_path(artist_commentary: { post_id: @commentary.post_id, original_title: "foo" }, format: "json"), @user

        assert_response 403
        assert_equal("ot1", @commentary.reload.original_title)
      end

      should "not allow banned users to update commentary" do
        put_auth create_or_update_artist_commentaries_path(artist_commentary: { post_id: @commentary.post_id, original_title: "foo" }, format: "json"), create(:banned_user)

        assert_response 403
        assert_equal("ot1", @commentary.reload.original_title)
      end

      should "work for /posts/:post_id/artist_commentary/create_or_update" do
        assert_difference("ArtistCommentary.count", 1) do
          put_auth create_or_update_post_artist_commentary_path(post_id: create(:post).id, artist_commentary: { original_title: "foo" }), @user, xhr: true
        end

        assert_response :success
      end

      should "rate limit commentaries on different posts by level and experience" do
        member = create(:user)

        put_auth create_or_update_post_artist_commentary_path(create(:post)), create(:builder_user), params: { artist_commentary: { original_title: "foo" }}
        assert_rate_limit("artist_commentaries:write", per_minute: 24, burst: 60)

        put_auth create_or_update_post_artist_commentary_path(create(:post)), member, params: { artist_commentary: { original_title: "foo" }}
        assert_rate_limit("artist_commentaries:write", per_minute: 1, burst: 20)

        travel(25.hours)
        put_auth create_or_update_post_artist_commentary_path(create(:post)), member, params: { artist_commentary: { original_title: "foo" }}
        assert_rate_limit("artist_commentaries:write", per_minute: 4, burst: 30)
      end

      should "rate limit invalid commentaries separately" do
        put_auth create_or_update_post_artist_commentary_path(create(:post)), @user, params: { artist_commentary: { original_title: "x" * 601 }}
        assert_rate_limit("artist_commentaries:write:invalid", per_minute: 60, burst: 1)
      end

      should "tag the post without creating a new version when only the commentary tag is changed" do
        post = as(@user) { create(:post, tag_string: "aaaa") }
        commentary = as(@user) { create(:artist_commentary, post: post, original_title: "old title", original_description: "") }
        put_auth create_or_update_post_artist_commentary_path(post, format: :json), create(:user), params: { artist_commentary: { commentary_tags: "commentary" }}

        assert_response :success
        assert_equal("aaaa commentary", post.reload.tag_string)
        assert_equal("old title", commentary.reload.original_title)
        assert_equal(1, commentary.versions.count)
      end
    end

    context "revert action" do
      should "restore the commentary of the given version" do
        original_title = @commentary.original_title
        @commentary.update(original_title: "foo")
        @commentary.reload
        put_auth revert_artist_commentary_path(@commentary.post_id, version_id: @commentary.versions.first.id, format: "js"), @user
        assert_response :success
        assert_equal(original_title, @commentary.reload.original_title)
      end

      should "show an error if the old version is invalid" do
        version = @commentary.versions.first
        version.update_columns(original_title: "x" * 601)

        put_auth revert_artist_commentary_path(@commentary.post_id, version_id: version.id), @user
        assert_redirected_to @commentary.post
        assert_match(/Original title is too long/, flash[:notice])

        put_auth revert_artist_commentary_path(@commentary.post_id, version_id: version.id, format: "js"), @user
        assert_match(/Notice\.error\(.*Original title is too long/, response.body)

        put_auth revert_artist_commentary_path(@commentary.post_id, version_id: version.id, format: "json"), @user
        assert_response 422
      end

      should "return 404 when trying to revert a nonexistent commentary" do
        put_auth revert_artist_commentary_path(-1, version_id: -1, format: "js"), @user
        assert_response 404
      end

      should "return 404 for a post ID that isn't a whole number" do
        put_auth revert_artist_commentary_path("#{@commentary.post_id}abc", version_id: @commentary.versions.first.id, format: "js"), @user
        assert_response 404
      end

      should "not allow reverting to a previous version of another artist commentary" do
        put_auth revert_artist_commentary_path(@commentary.post_id, version_id: @other_commentary.versions.first.id, format: "js"), @user
        @commentary.reload
        assert_not_equal(@commentary.original_title, @other_commentary.original_title)
        assert_response :missing
      end

      should "return 400 for a version_id param that is an array or hash" do
        put_auth revert_artist_commentary_path(@commentary.post_id), @user, params: { version_id: [@commentary.versions.first.id] }
        assert_response 400

        put_auth revert_artist_commentary_path(@commentary.post_id), @user, params: { version_id: { a: @commentary.versions.first.id }}
        assert_response 400
      end

      should "leave the post's commentary tags alone when reverting" do
        post = as(@user) { create(:post, tag_string: "aaaa") }
        commentary = as(@user) { create(:artist_commentary, post: post, original_title: "old title", original_description: "") }
        old_version = commentary.versions.first
        as(create(:user)) { ArtistCommentary.find(commentary.id).update!(original_title: "new title") }
        post.reload.update!(tag_string: "aaaa partial_commentary")

        put_auth revert_artist_commentary_path(post.id, version_id: old_version.id, format: :json), @user

        assert_response :success
        assert_equal("old title", commentary.reload.original_title)
        assert_equal("aaaa partial_commentary", post.reload.tag_string)
      end
    end
  end
end
