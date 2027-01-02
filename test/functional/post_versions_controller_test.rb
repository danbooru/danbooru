require "test_helper"

class PostVersionsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @user = create(:user)

    as(@user) do
      @post = create(:post, tag_string: "tagme", rating: "s", source: "http://blah.com")
      travel(2.hours) { @post.update(tag_string: "1 2", source: "http://xxx.com") }
      travel(4.hours) { @post.update(tag_string: "2 3", rating: "e") }
      @post2 = create(:post)
    end
  end

  context "The post versions controller" do
    context "when the archive service isn't configured" do
      should "return a 501 error" do
        PostVersion.stubs(:enabled?).returns(false)
        get post_versions_path

        assert_response 501
        assert_select "p", text: /This feature isn't available/
      end
    end

    context "search action" do
      should "keep the search params in the form" do
        get search_post_versions_path(search: { updater_name: "foo", source_changed: "true" })

        assert_response :success
        assert_select "form[action='#{post_versions_path}']" do
          assert_select "input[name='search[updater_name]'][value=foo]"
          assert_select "select[name='search[source_changed]'] option[selected][value=true]"
        end
      end

      should "keep the uploader in the form" do
        get search_post_versions_path(search: { post: { uploader_name: "foo" }})
        assert_response :success
        assert_select "input[name='search[post][uploader_name]'][value=foo]"

        get search_post_versions_path(search: { uploader_name: "foo" })
        assert_response :success
        assert_select "input[name='search[post][uploader_name]'][value=foo]"
      end

      should "not fail if the post param isn't a hash" do
        get search_post_versions_path(search: { post: "foo" })
        assert_response :success

        get search_post_versions_path(search: { post: ["foo"] })
        assert_response :success
      end

      should "keep whether uploads are included selected" do
        get search_post_versions_path(search: { is_new: "false" })
        assert_response :success
        assert_select "select[name='search[is_new]'] option[selected]", text: "No", count: 1

        get search_post_versions_path(search: { is_new: "true" })
        assert_response :success
        assert_select "select[name='search[is_new]'] option[selected]", text: "Only", count: 1
      end
    end

    context "index action" do
      should "return 422 for true/false params that aren't true or false" do
        get_auth post_versions_path, @user, params: { search: { is_new: "abc" }}, as: :json
        assert_response 422
        assert_equal("is_new must be true or false", response.parsed_body["message"])
      end

      should "return 422 for tag change params that aren't strings" do
        get_auth post_versions_path, @user, params: { search: { changed_tags: ["tagme"] }}, as: :json
        assert_response 422
        assert_equal("changed_tags must be a string", response.parsed_body["message"])

        get_auth post_versions_path, @user, params: { search: { all_changed_tags: ["tagme"] }}, as: :json
        assert_response 422

        get_auth post_versions_path, @user, params: { search: { any_changed_tags: { a: "tagme" }}}, as: :json
        assert_response 422

        get_auth post_versions_path, @user, params: { search: { tag_matches: ["tagme"] }}, as: :json
        assert_response 422
        assert_equal("tag_matches must be a string", response.parsed_body["message"])

        get_auth post_versions_path, @user, params: { search: { tag_matches: { a: "tagme" }}}, as: :json
        assert_response 422
      end

      should "combine a search by changed tags with other filters" do
        post = create(:post, tag_string: "aaa bbb")
        create(:post, tag_string: "aaa bbb")

        get post_versions_path(search: { any_changed_tags: "aaa bbb", post_id: post.id }), as: :json
        assert_response :success
        assert_equal([post.id], response.parsed_body.pluck("post_id"))
      end

      should "return 422 for an updater_name param that isn't a string" do
        get_auth post_versions_path, @user, params: { search: { updater_name: ["a"] }}, as: :json
        assert_response 422
        assert_equal("updater_name must be a string", response.parsed_body["message"])
      end

      should "return nothing for an updater_name that doesn't exist" do
        @post.versions.update_all(updater_id: nil) # rubocop:disable Rails/SkipsModelValidations

        get post_versions_path, params: { search: { updater_name: "no_such_user" }}, as: :json
        assert_response :success
        assert_equal([], response.parsed_body)
      end

      should "search by updater" do
        other_user = create(:user)
        as(other_user) { @post2.update!(tag_string: "other") }
        version = @post2.versions.find_by!(updater: other_user)

        get post_versions_path(search: { updater_name: other_user.name }), as: :json
        assert_equal([version.id], response.parsed_body.pluck("id"))

        get post_versions_path(search: { updater: { name: other_user.name }}), as: :json
        assert_equal([version.id], response.parsed_body.pluck("id"))

        get post_versions_path(search: { updater_id: other_user.id }), as: :json
        assert_equal([version.id], response.parsed_body.pluck("id"))
      end

      should "search by the post and its uploader" do
        uploader = create(:user)
        post = as(uploader) { create(:post, uploader: uploader, tag_string: "tagme") }

        get post_versions_path(search: { post: { uploader_name: uploader.name }}), as: :json
        assert_response :success
        assert_equal(post.versions.ids, response.parsed_body.pluck("id"))

        get post_versions_path(search: { uploader: { name: uploader.name }}), as: :json
        assert_response :success
        assert_equal(post.versions.ids, response.parsed_body.pluck("id"))

        get post_versions_path(search: { post_tags_match: "id:#{post.id}" }), as: :json
        assert_response :success
        assert_equal(post.versions.ids, response.parsed_body.pluck("id"))

        get post_versions_path(search: { post: { uploader_name: "nonexistent" }}), as: :json
        assert_response :success
        assert_equal([], response.parsed_body)
      end

      should "list edits by other users to a user's uploads for search[uploader_name] and search[updater_id_not]" do
        uploader = create(:user)
        other_user = create(:user)
        post = as(uploader) { create(:post, uploader: uploader, tag_string: "tagme") }
        as(other_user) { post.update!(tag_string: "tagme other") }
        as(uploader) { post.update!(tag_string: "tagme other mine") }

        get post_versions_path(search: { uploader_name: uploader.name, updater_id_not: uploader.id }), as: :json
        assert_response :success
        assert_equal([post.versions.second.id], response.parsed_body.pluck("id"))

        get post_versions_path(search: { uploader_name: uploader.name }), as: :json
        assert_response :success
        assert_equal(post.versions.ids.sort, response.parsed_body.pluck("id").sort)

        get post_versions_path(search: { uploader_name: "nonexistent" }), as: :json
        assert_response :success
        assert_equal([], response.parsed_body)
      end

      should "keep the uploader and edits by others filters in the search form" do
        get post_versions_path(search: { post: { uploader_name: @user.name }, updater_id_not: @user.id, is_new: false })

        assert_response :success
        assert_select "form input[name='search[post][uploader_name]'][value=?]", @user.name
        assert_select "form input[type=hidden][name='search[updater_id_not]'][value=?]", @user.id.to_s
        assert_select "form input[type=hidden][name='search[is_new]'][value=?]", "false"
      end

      should "keep the uploader in the search form for the old search[uploader_name] param" do
        get post_versions_path(search: { uploader_name: @user.name })

        assert_response :success
        assert_select "form input[name='search[post][uploader_name]'][value=?]", @user.name
      end

      should "not add hidden filters to the search form when they aren't used" do
        get post_versions_path

        assert_response :success
        assert_select "form input[name='search[post][uploader_name]']"
        assert_select "form input[name='search[updater_id_not]']", count: 0
        assert_select "form input[name='search[is_new]']", count: 0
      end

      should "return 422 for an uploader_name param that isn't a string" do
        get post_versions_path, params: { search: { uploader_name: ["a"] }}, as: :json
        assert_response 422
        assert_equal("uploader_name must be a string", response.parsed_body["message"])
      end

      should "count the total number of pages for searches by post ID" do
        get post_versions_path(search: { post_id: @post.id }, limit: 3)

        assert_response :success
        assert_select "#post-version-#{@post.versions[2].id}"
        assert_select "a.paginator-next", count: 0
      end

      should "not count the total number of pages for other searches" do
        get post_versions_path(search: { updater_name: @user.name }, limit: 4)

        assert_response :success
        assert_select "a.paginator-next"
      end

      should "show the paginator on an empty page of results" do
        get post_versions_path(search: { changed_tags: "1" }, page: 4)

        assert_response :success
        assert_select "a.paginator-prev[href=?]", post_versions_path(search: { changed_tags: "1" }, page: 3)
      end

      should "list all versions" do
        get_auth post_versions_path, @user
        assert_response :success
        assert_select "#post-version-#{@post.versions[0].id}"
        assert_select "#post-version-#{@post.versions[1].id}"
        assert_select "#post-version-#{@post.versions[2].id}"
      end

      should "mark tags that were changed by a later version as obsolete" do
        get post_versions_path(search: { post_id: @post.id })

        assert_response :success
        assert_select "#post-version-#{@post.versions[1].id} ins.diff-obsolete", text: "1"
        assert_select "#post-version-#{@post.versions[1].id} ins:not(.diff-obsolete)", text: "2"
        assert_select "#post-version-#{@post.versions[1].id} del:not(.diff-obsolete)", text: "tagme"
      end

      should "let members undo edits and revert to a version, except the first version's edit" do
        versions = @post.versions
        get post_versions_path(search: { post_id: @post.id })
        assert_response :success
        assert_select "a.post-version-undo-link", count: 0
        assert_select "a", text: "Revert to", count: 0

        get_auth post_versions_path(search: { post_id: @post.id }), @user
        assert_response :success
        assert_select "a[data-method=put][href='#{undo_post_version_path(versions[1])}']", text: "Undo"
        assert_select "a[data-method=put][href='#{undo_post_version_path(versions[0])}']", count: 0
        assert_select "a[data-method=put][href='#{revert_post_path(@post, version_id: versions[0].id)}']", text: "Revert to"

        get_auth post_versions_path, @user
        assert_response :success
        assert_select "a.post-version-undo-link", text: "Undo", count: 2
        assert_select "a", text: "Revert to", count: 0
      end

      should "show the revert links for a single post, but not for a list or range of posts" do
        get_auth post_versions_path(search: { post_id: @post.id }), @user
        assert_response :success
        assert_select "#p-revert-listing a", text: "Revert to", count: 3

        get_auth post_versions_path(search: { post_id: "#{@post.id},#{@post.id + 1}" }), @user
        assert_response :success
        assert_select "#p-standard-listing a", text: /tagme/, minimum: 1
        assert_select "a", text: "Revert to", count: 0

        get_auth post_versions_path(search: { post_id: ">=#{@post.id}" }), @user
        assert_response :success
        assert_select "a", text: "Revert to", count: 0
      end

      should "not let banned users undo edits or revert to a version" do
        get_auth post_versions_path(search: { post_id: @post.id }), create(:banned_user)

        assert_response :success
        assert_select "#post-version-#{@post.versions[0].id}"
        assert_select "a.post-version-undo-link", count: 0
        assert_select "a", text: "Revert to", count: 0
      end

      should "let builders select several edits to undo" do
        get_auth post_versions_path(search: { post_id: @post.id }), @user
        assert_response :success
        assert_select ".post-version-select-checkbox", count: 0

        get_auth post_versions_path(search: { post_id: @post.id }), create(:builder_user)
        assert_response :success
        assert_select "#post-version-select-all-checkbox"
        assert_select "#post-version-#{@post.versions[0].id} .post-version-select-checkbox[disabled]"
        assert_select "#post-version-#{@post.versions[1].id} .post-version-select-checkbox:not([disabled])"
      end

      should "show the tags added by the first version" do
        get post_versions_path(search: { post_id: @post.id })

        assert_response :success
        assert_select "#post-version-#{@post.versions[0].id} ins.diff-obsolete", text: "tagme"
        assert_select "#post-version-#{@post.versions[0].id} ins.diff-obsolete", text: "rating:s"
      end

      should "show the rating as none for old versions without a rating" do
        version = as(@user) { create(:post_version, post: @post2, version: 2, rating: nil) }

        get post_versions_path(search: { post_id: @post2.id })

        assert_response :success
        assert_select "#post-version-#{version.id} .tags-column a[href='#{posts_path(tags: "rating:none")}']", text: "none"
      end

      should "collapse the tags of versions with a large number of tags" do
        stub_const(PostVersion, :MAX_DISPLAY_TAGS, 1) do
          get post_versions_path(search: { post_id: @post.id })
        end

        assert_response :success
        assert_select "#post-version-#{@post.versions[1].id} .tags-column details", text: /2 tags\s+1 2/
        assert_select "#post-version-#{@post.versions[1].id} .edits-column details", text: /2 tags added\s+1 2/
        assert_select "#post-version-#{@post.versions[1].id} .edits-column details", text: /1 tag removed\s+tagme/
      end

      should "show edits to posts that don't exist" do
        version = @post.versions[1]
        Post.where(id: @post.id).delete_all

        get_auth post_versions_path, @user
        assert_response :success
        assert_select "#post-version-#{version.id} ins:not(.diff-obsolete)", text: "1"
        assert_select "#post-version-#{version.id} del:not(.diff-obsolete)", text: "tagme"
        assert_select "#post-version-#{@post2.versions[0].id}"

        get_auth post_versions_path(search: { post_id: @post.id }), @user
        assert_response :success
        assert_select "#post-version-#{version.id}"
      end

      should "show the history of a post that no longer exists" do
        Post.where(id: @post.id).delete_all

        get_auth post_versions_path(search: { post_id: @post.id }), @user
        assert_response :success
        assert_select "#post-versions-table tbody tr", count: 3
        assert_select "a", text: "Revert to", count: 0
      end

      should "list a post's versions by version number when their IDs and timestamps are out of order" do
        timestamp = @post2.versions.first.updated_at
        v3 = as(@user) { create(:post_version, post: @post2, version: 3, updated_at: timestamp) }
        v2 = as(@user) { create(:post_version, post: @post2, version: 2, updated_at: timestamp) }

        v1 = @post2.versions.first

        get post_versions_path(search: { post_id: @post2.id }), as: :json
        assert_response :success
        assert_equal([v3.id, v2.id, v1.id], response.parsed_body.pluck("id"))

        get post_versions_path(search: { post_id: @post2.id })
        assert_response :success
        assert_equal(["post-version-#{v3.id}", "post-version-#{v2.id}", "post-version-#{v1.id}"], css_select("#post-versions-table tbody tr").pluck("id"))

        get post_versions_path(search: { post_id: @post2.id, order: "custom", id: "#{v2.id},#{v1.id},#{v3.id}" }), as: :json
        assert_response :success
        assert_equal([v2.id, v1.id, v3.id], response.parsed_body.pluck("id"))
      end

      should "return 422 for a post_id param that's an array or a hash" do
        get post_versions_path, params: { search: { post_id: [@post.id] }}, as: :json
        assert_response 422

        get post_versions_path, params: { search: { post_id: { a: @post.id }}}, as: :json
        assert_response 422
      end

      should "show every post when searching for multiple post IDs" do
        get_auth post_versions_path, @user, params: { search: { post_id: "#{@post.id},#{@post2.id}" }}

        assert_response :success
        assert_select "h1", text: "Post History"
        assert_select "#p-standard-listing"
        assert_select "#post-versions-table #post_#{@post.id}"
        assert_select "#post-versions-table #post_#{@post2.id}"
      end

      should "list all versions that match the search criteria" do
        get_auth post_versions_path, @user, params: { search: { post_id: @post.id }}
        assert_response :success
        assert_select "#post-version-#{@post2.versions[0].id}", false
      end

      should "list all versions for search[changed_tags]" do
        get post_versions_path(search: { changed_tags: "1" }), as: :json
        assert_response :success
        assert_equal @post.versions[1].id, response.parsed_body[1]["id"].to_i
        assert_equal @post.versions[2].id, response.parsed_body[0]["id"].to_i

        get post_versions_path(search: { changed_tags: "1 2" }), as: :json
        assert_response :success
        assert_equal @post.versions[1].id, response.parsed_body[0]["id"].to_i
      end

      should "not allow searching for more than 100 changed tags" do
        tags = (1..101).map { |n| "t#{n}" }

        get post_versions_path(search: { changed_tags: tags.first(100).join(" ") }), as: :json
        assert_response :success

        get post_versions_path(search: { changed_tags: tags.join(" ") }), as: :json
        assert_response 422

        get post_versions_path(search: { all_changed_tags: tags.join(" ") }), as: :json
        assert_response 422

        get post_versions_path(search: { any_changed_tags: tags.join(" ") }), as: :json
        assert_response 422
      end

      should "list all versions for search[tag_matches]" do
        get post_versions_path(search: { tag_matches: "tagme" }), as: :json
        assert_response :success
        assert_equal @post.versions[0].id, response.parsed_body[0]["id"].to_i
        assert_equal 1, response.parsed_body.length
      end

      should "match whole tags for search[tag_matches]" do
        get post_versions_path(search: { post_id: @post.id, tag_matches: "tag" }), as: :json
        assert_response :success
        assert_equal([], response.parsed_body.pluck("id"))

        get post_versions_path(search: { post_id: @post.id, tag_matches: "TAG*" }), as: :json
        assert_response :success
        assert_equal([@post.versions[0].id], response.parsed_body.pluck("id"))

        get post_versions_path(search: { post_id: @post.id, tag_matches: "2" }), as: :json
        assert_response :success
        assert_equal([@post.versions[2].id, @post.versions[1].id], response.parsed_body.pluck("id"))

        get post_versions_path(search: { post_id: @post.id, tag_matches: "　2　" }), as: :json
        assert_response :success
        assert_equal([@post.versions[2].id, @post.versions[1].id], response.parsed_body.pluck("id"))

        get post_versions_path(search: { post_id: @post.id, tag_matches: "1*3" }), as: :json
        assert_response :success
        assert_equal([], response.parsed_body.pluck("id"))
      end

      should "include source changes in added_tags and removed_tags in the API" do
        [nil, "id,added_tags,removed_tags"].each do |only|
          get post_versions_path(search: { id: @post.versions[1].id }, only: only), as: :json

          assert_response :success
          assert_equal(%w[1 2 source:http://xxx.com], response.parsed_body[0]["added_tags"].sort)
          assert_equal(%w[source:http://blah.com tagme], response.parsed_body[0]["removed_tags"].sort)
        end
      end

      should "render an empty post history for a post that doesn't exist" do
        get_auth post_versions_path(search: { post_id: 0 }), create(:user)

        assert_response :success
        assert_select "h1", text: "Post History"
        assert_select "#post-versions-table", count: 0
      end

      should "find a tag with one backslash" do
        as(create(:user)) { create(:post_version, tags: "tagme \\\\o/") }
        version = as(create(:user)) { create(:post_version, tags: "tagme \\o/") }

        get post_versions_path(format: :json, search: { tag_matches: "\\o/" })
        assert_response :success
        assert_equal([version.id], response.parsed_body.pluck("id"))
      end

      should "link to a search that finds the post for sources that aren't URLs" do
        user = create(:gold_user)

        post = create(:post, source: "https://www.example.com")
        as(user) { post.update!(source: "file provided by the artist") }

        get_auth post_versions_path(search: { post_id: post.id }), user
        assert_response :success
        link = css_select("ins a").find { |a| a.text.include?("file provided") }

        get_auth link["href"], user
        assert_select "#post_#{post.id}"
      end
    end

    context "undo action" do
      should "undo the edit" do
        put_auth undo_post_version_path(@post.versions.second), @user
        assert_response :redirect
        assert_equal("e", @post.reload.rating)
        assert_equal("3 tagme", @post.tag_string)
        assert_equal("http://blah.com", @post.source)
      end

      should "undo adding a parent" do
        as(@user) { travel(6.hours) { @post.update!(parent_id: @post2.id) } }

        put_auth undo_post_version_path(@post.versions.last), @user

        assert_response :redirect
        assert_nil(@post.reload.parent_id)
        assert_equal("2 3", @post.tag_string)
      end

      should "undo removing a parent" do
        as(@user) do
          travel(6.hours) { @post.update!(parent_id: @post2.id) }
          travel(8.hours) { @post.update!(parent_id: nil) }
        end

        put_auth undo_post_version_path(@post.versions.last), @user

        assert_response :redirect
        assert_equal(@post2.id, @post.reload.parent_id)
        assert_equal("2 3", @post.tag_string)
      end

      should "show the validation errors when undoing the removal of a parent that no longer exists" do
        parent = create(:post)
        as(@user) do
          travel(6.hours) { @post.update!(parent_id: parent.id) }
          travel(8.hours) { @post.update!(parent_id: nil) }
        end
        version = @post.versions.order(:version).last
        parent.destroy!

        put_auth undo_post_version_path(version, format: :json), @user

        assert_response 422
        assert_equal(["post does not exist"], response.parsed_body["errors"].values.flatten.map(&:downcase).uniq)
        assert_nil(@post.reload.parent_id)
      end

      should "show the validation errors if undoing the edit would make the post invalid" do
        version = @post.versions.second
        @post.versions.first.tap { |first| first.source = "http://blah.com/#{"x" * 1200}" }.save!(validate: false)

        put_auth undo_post_version_path(version), @user
        assert_redirected_to post_versions_path(search: { post_id: @post.id })
        assert_match(/Source is too long/, flash[:notice])

        put_auth undo_post_version_path(version, format: :js), @user
        assert_match(/Notice\.error\(.*Source is too long/, response.body)

        put_auth undo_post_version_path(version, format: :json), @user
        assert_response 422
        assert_equal(["is too long (maximum is 1200 characters)"], response.parsed_body.dig("errors", "source"))

        assert_equal("2 3", @post.reload.tag_string)
        assert_equal("http://xxx.com", @post.source)
      end

      should "keep an edit saved after the post was loaded" do
        version = @post.versions.second
        stale_version = PostVersion.find(version.id)
        stale_version.post.tag_string
        PostVersion.stubs(:find).with(version.id.to_s).returns(stale_version)
        as(create(:user)) { @post.update!(tag_string: "2 3 zzzz") }

        put_auth undo_post_version_path(version), @user

        assert_response :redirect
        assert_equal("3 tagme zzzz", @post.reload.tag_string)
        assert_equal(1, Tag.find_by_name("zzzz").post_count)
      end

      should "not allow undoing edits to a post that was banned after it was loaded" do
        version = @post.versions.second
        stale_version = PostVersion.find(version.id)
        stale_version.post.tag_string
        PostVersion.stubs(:find).with(version.id.to_s).returns(stale_version)
        @post.update!(is_banned: true)

        put_auth undo_post_version_path(version), create(:user)

        assert_response 403
        assert_equal("2 3", @post.reload.tag_string)
      end

      should "not allow undoing edits to posts that don't exist" do
        version = @post.versions.second
        Post.where(id: @post.id).delete_all

        put_auth undo_post_version_path(version), @user

        assert_response 403
      end

      should "not allow undoing edits to posts the user can't see" do
        @post.update!(is_banned: true)
        put_auth undo_post_version_path(@post.versions.second), create(:user)
        assert_response 403
        assert_equal("2 3", @post.reload.tag_string)
      end

      should "not allow non-members to undo edits" do
        put undo_post_version_path(@post.versions.first)
        assert_response 403
        assert_equal("2 3", @post.reload.tag_string)
      end

      should "restore a removed tag under its new name if it has been aliased since" do
        post = as(@user) { create(:post, tag_string: "aaa old_name") }
        travel(2.hours)
        as(create(:user)) { post.update!(tag_string: "aaa") }
        create(:tag_alias, antecedent_name: "old_name", consequent_name: "new_name")

        put_auth undo_post_version_path(post.versions.second), @user

        assert_response :redirect
        assert_equal("aaa new_name", post.reload.tag_string)
      end

      should "restore tags with symbols and a text source with quotes" do
        post = as(@user) { create(:post, tag_string: 'aaa foo_(bar) c++ :) \m/ ^_^', source: 'File provided by artist "x"') }
        tag_string = post.tag_string
        travel(2.hours)
        as(create(:user)) { post.update!(tag_string: "aaa", source: "https://a.com/1") }

        put_auth undo_post_version_path(post.versions.second), @user

        assert_response :redirect
        assert_equal(tag_string, post.reload.tag_string)
        assert_equal(%w[:) \m/ ^_^ aaa c++ foo_(bar) non-web_source], post.tag_array.sort)
        assert_equal('File provided by artist "x"', post.source)
      end

      should "restore a text source that looks like a metatag" do
        post = as(@user) { create(:post, tag_string: "aaa", source: "source: foo rating:e") }
        travel(2.hours)
        as(create(:user)) { post.update!(source: "https://a.com/1") }

        put_auth undo_post_version_path(post.versions.second), @user

        assert_response :redirect
        assert_equal("source: foo rating:e", post.reload.source)
        assert_equal("q", post.rating)
      end

      should "remove added tags with symbols" do
        post = as(@user) { create(:post, tag_string: "aaa") }
        travel(2.hours)
        as(create(:user)) { post.update!(tag_string: 'aaa foo_(bar) c++ :) \m/ ^_^') }

        put_auth undo_post_version_path(post.versions.second), @user

        assert_response :redirect
        assert_equal("aaa", post.reload.tag_string)
      end

      should "keep the rating when the previous version doesn't have one" do
        post = as(@user) { create(:post, tag_string: "aaa", rating: "s") }
        post.versions.first.update_columns(rating: nil) # rubocop:disable Rails/SkipsModelValidations
        travel(2.hours)
        as(create(:user)) { post.update!(tag_string: "bbb", rating: "q") }

        put_auth undo_post_version_path(post.versions.second), @user

        assert_response :redirect
        assert_nil(flash[:notice])
        assert_equal("aaa", post.reload.tag_string)
        assert_equal("q", post.rating)
      end

      should "say how many changes were undone" do
        user = create(:user)
        post = as(user) { create(:post, tag_string: "aaa bbb") }
        travel(2.hours)
        as(create(:user)) { post.update!(tag_string: "aaa bbb ccc") }

        put_auth undo_post_version_path(post.versions.find_by!(version: 2)), user, xhr: true

        assert_response :success
        assert_equal("aaa bbb", post.reload.tag_string)
        assert_match(/1 change undone/, response.body)
      end
    end
  end
end
